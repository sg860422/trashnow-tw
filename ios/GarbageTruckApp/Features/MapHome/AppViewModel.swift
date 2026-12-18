import CoreLocation
import Foundation
import MapKit
import SwiftUI
import UIKit
import WidgetKit

@MainActor
@Observable
final class AppViewModel {
    // MARK: - Core State
    var selectedCity: CityCode = AppGroupStore.shared.selectedCity
    /// Full city stop list (kept off the map to guarantee 60fps even with 26,500+ New Taipei stops).
    var stops: [TrashStop] = []
    /// Strictly capped at the 5 nearest stops whose scheduled time today has NOT passed yet.
    var nearbyUpcomingStops: [NearbyUpcomingStop] = []
    /// Best rescue stop within a 5-minute walk that arrives soonest (or is parked & still catchable).
    var fastestCatchableStop: FastestCatchableStop?
    var hasUpcomingToday: Bool = true
    var selectedStop: TrashStop?
    var favoriteStopIDs: Set<String> = AppGroupStore.shared.favoriteStopIDs
    var enabledReminderStopIDs: Set<String> = AppGroupStore.shared.enabledReminderStopIDs

    // MARK: - Live & Special Data
    var liveSnapshot: LiveTruckResponse?
    var holidays: [HolidayRecord] = []
    var liveAlerts: [SpecialAlert] = []
    var recycleItems: [RecycleItem] = []

    // MARK: - User & UI State
    var now: Date = Date()
    var walkingMinutes: Int = 3
    var reminderLeadMinutes: Int = AppGroupStore.shared.reminderLeadMinutes
    var bufferMinutes: Int = AppGroupStore.shared.bufferMinutes
    var isLoadingCity: Bool = false
    var isLocatingUser: Bool = false
    var lastSelectionFromSearch: Bool = false
    var cameraPosition: MapCameraPosition = .automatic

    // MARK: - Sheets
    var isSearchPresented: Bool = false
    var isRecycleGuidePresented: Bool = false
    var isSettingsPresented: Bool = false

    // MARK: - Services
    let locationService = LocationService()
    let notificationManager = NotificationManager.shared
    let liveActivityManager = LiveActivityManager.shared

    private var livePollingTask: Task<Void, Never>?
    private var minuteTickTask: Task<Void, Never>?
    private var walkingCalcTask: Task<Void, Never>?

    init() {
        // Instant frame-1 paint from cached pinned stop so the UI never shows a blank screen
        if let pinned = AppGroupStore.shared.loadPinnedSnapshot() {
            self.selectedStop = pinned.stop
            self.selectedCity = pinned.stop.city
            self.walkingMinutes = pinned.walkingMinutes
            self.cameraPosition = .region(
                MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: pinned.stop.latitude, longitude: pinned.stop.longitude),
                    span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
                )
            )
        }
    }

    var resolver: SpecialScheduleResolver {
        SpecialScheduleResolver(holidays: holidays, liveAlerts: liveAlerts)
    }

    var activeSpecialBanner: SpecialDayBanner? {
        resolver.banner(for: selectedCity, on: now)
    }

    var selectedArrivalInfo: NextArrivalInfo? {
        guard let stop = selectedStop else { return nil }
        return ScheduleCalculator.nextArrival(
            for: stop,
            now: now,
            walkingMinutes: walkingMinutes,
            bufferMinutes: bufferMinutes,
            resolver: resolver
        )
    }

    var selectedTrust: DataSourceTrust {
        guard let stop = selectedStop else {
            return .scheduledEstimate(reason: "載入中")
        }
        return LiveTruckService.shared.evaluateTrust(for: stop, snapshot: liveSnapshot, now: now)
    }

    /// Map pins strictly limited to the 5 nearest upcoming stops + fastest catchable rescue stop (+ selectedStop if searched).
    var visibleMapStops: [TrashStop] {
        var result = nearbyUpcomingStops.map(\.stop)
        if let rescue = fastestCatchableStop?.stop, !result.contains(where: { $0.id == rescue.id }) {
            result.insert(rescue, at: 0)
        }
        if let selected = selectedStop, !result.contains(where: { $0.id == selected.id }) {
            result.insert(selected, at: 0)
        }
        return result
    }

    /// Only render live trucks within 3 km of the user/selected stop so map stays ultra clean & fast.
    var visibleLiveTrucks: [LiveTruck] {
        guard let trucks = liveSnapshot?.trucks, !trucks.isEmpty else { return [] }
        let refLat = locationService.lastCoordinate?.latitude ?? selectedStop?.latitude ?? selectedCity.defaultLatitude
        let refLng = locationService.lastCoordinate?.longitude ?? selectedStop?.longitude ?? selectedCity.defaultLongitude
        return trucks.filter {
            ScheduleCalculator.distanceMeters(lat1: refLat, lon1: refLng, lat2: $0.lat, lon2: $0.lng) <= 3000
        }
    }

    // MARK: - Lifecycle (Fast & Auto-Locating)

    func bootstrap() async {
        liveActivityManager.restoreExistingActivityIfAny()
        await notificationManager.refreshStatus()

        // 1. Kick off lightweight metadata + single-shot auto-locate IN PARALLEL!
        async let loadedHolidays = CityPackRepository.shared.loadHolidays()
        async let loadedItems = CityPackRepository.shared.loadRecycleItems()
        async let loadedAlerts = LiveTruckService.shared.fetchAlerts()

        isLocatingUser = true
        async let userCoordTask = locationService.requestSingleLocation()

        // Paint cached/seed city stops immediately while waiting for GPS so startup feels instant
        let initialCity = selectedCity
        async let initialStopsTask = CityPackRepository.shared.loadStops(for: initialCity)

        holidays = await loadedHolidays
        recycleItems = await loadedItems
        liveAlerts = await loadedAlerts

        let userCoord = await userCoordTask
        isLocatingUser = false

        if let coord = userCoord {
            let detectedCity = CityCode.nearest(latitude: coord.latitude, longitude: coord.longitude)
            if detectedCity == initialCity {
                stops = await initialStopsTask
                selectedCity = detectedCity
                AppGroupStore.shared.selectedCity = detectedCity
            } else {
                // User is in a different municipality -> switch automatically
                selectedCity = detectedCity
                AppGroupStore.shared.selectedCity = detectedCity
                isLoadingCity = true
                stops = await CityPackRepository.shared.loadStops(for: detectedCity)
                isLoadingCity = false
            }
            await recomputeNearestFiveUpcoming(near: coord, autoSelectFirst: true, fitCameraToAllFive: true)
        } else {
            // Location denied or unavailable -> smoothly show nearest 5 upcoming stops around cached/default center
            stops = await initialStopsTask
            let fallbackCoord = CLLocationCoordinate2D(
                latitude: selectedStop?.latitude ?? selectedCity.defaultLatitude,
                longitude: selectedStop?.longitude ?? selectedCity.defaultLongitude
            )
            await recomputeNearestFiveUpcoming(near: fallbackCoord, autoSelectFirst: selectedStop == nil, fitCameraToAllFive: true)
        }

        await refreshLiveTrucksIfAppropriate(force: true)
        startForegroundTimers()
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            now = Date()
            liveActivityManager.restoreExistingActivityIfAny()
            startForegroundTimers()
            // Re-filter the 5 upcoming stops when returning to foreground so passed stops drop off immediately
            if !stops.isEmpty {
                let ref = locationService.lastCoordinate ?? CLLocationCoordinate2D(
                    latitude: selectedStop?.latitude ?? selectedCity.defaultLatitude,
                    longitude: selectedStop?.longitude ?? selectedCity.defaultLongitude
                )
                Task {
                    await recomputeNearestFiveUpcoming(near: ref, autoSelectFirst: false, fitCameraToAllFive: false)
                }
            }
        case .background, .inactive:
            stopForegroundTimers()
        @unknown default:
            break
        }
    }

    // MARK: - City & Stop Selection

    func loadCity(_ city: CityCode) async {
        isLoadingCity = true
        selectedCity = city
        AppGroupStore.shared.selectedCity = city

        // Show seed stops immediately while fetching full pack if not yet cached
        let fullStops = await CityPackRepository.shared.loadStops(for: city)
        stops = fullStops
        isLoadingCity = false

        let refCoord: CLLocationCoordinate2D
        if let user = locationService.lastCoordinate,
           CityCode.nearest(latitude: user.latitude, longitude: user.longitude) == city {
            refCoord = user
        } else {
            refCoord = CLLocationCoordinate2D(latitude: city.defaultLatitude, longitude: city.defaultLongitude)
        }

        await recomputeNearestFiveUpcoming(near: refCoord, autoSelectFirst: true, fitCameraToAllFive: true)
        await refreshLiveTrucksIfAppropriate(force: true)
    }

    func locateUserAndSelectNearest() async {
        triggerHaptic(.light)
        isLocatingUser = true
        let coord = await locationService.requestSingleLocation()
        isLocatingUser = false

        guard let coord else { return }

        let nearestCity = CityCode.nearest(latitude: coord.latitude, longitude: coord.longitude)
        if nearestCity != selectedCity || stops.isEmpty {
            selectedCity = nearestCity
            AppGroupStore.shared.selectedCity = nearestCity
            isLoadingCity = true
            stops = await CityPackRepository.shared.loadStops(for: nearestCity)
            isLoadingCity = false
        }

        await recomputeNearestFiveUpcoming(near: coord, autoSelectFirst: true, fitCameraToAllFive: true)
        await refreshLiveTrucksIfAppropriate(force: true)
    }

    /// Runs the 5-nearest-upcoming filter off the main thread in < 2ms, updates map pins,
    /// and neatly frames the user + 5 stops above the bottom sheet.
    func recomputeNearestFiveUpcoming(
        near coord: CLLocationCoordinate2D,
        autoSelectFirst: Bool,
        fitCameraToAllFive: Bool
    ) async {
        let allStops = stops
        let currentNow = now
        let currentResolver = resolver

        let result = await Task.detached(priority: .userInitiated) {
            ScheduleCalculator.nearestUpcomingStops(
                from: allStops,
                nearLatitude: coord.latitude,
                nearLongitude: coord.longitude,
                limit: 5,
                now: currentNow,
                resolver: currentResolver
            )
        }.value

        nearbyUpcomingStops = result.stops
        fastestCatchableStop = result.fastestCatchable
        hasUpcomingToday = result.hasUpcomingToday

        if autoSelectFirst, let first = result.stops.first?.stop {
            await selectStop(first, centerMap: !fitCameraToAllFive)
        }

        if fitCameraToAllFive {
            var frameStops = result.stops.map(\.stop)
            if let rescue = result.fastestCatchable?.stop, !frameStops.contains(where: { $0.id == rescue.id }) {
                frameStops.append(rescue)
            }
            frameCamera(userCoord: locationService.lastCoordinate, stops: frameStops)
        }
    }

    func selectStop(_ stop: TrashStop, centerMap: Bool = true, fromSearch: Bool = false) async {
        triggerHaptic(.light)
        selectedStop = stop
        lastSelectionFromSearch = fromSearch
        // Instant heuristic walking minutes first, then refine asynchronously via MKDirections
        walkingMinutes = locationService.cachedOrHeuristicWalkingMinutes(to: stop)

        if centerMap {
            withAnimation(.easeInOut(duration: 0.3)) {
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: CLLocationCoordinate2D(latitude: stop.latitude - 0.0012, longitude: stop.longitude),
                        span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
                    )
                )
            }
        }

        syncAppGroupSnapshot()

        walkingCalcTask?.cancel()
        walkingCalcTask = Task { [weak self] in
            guard let self else { return }
            let refined = await self.locationService.walkingMinutes(to: stop)
            guard !Task.isCancelled, self.selectedStop?.id == stop.id else { return }
            if refined != self.walkingMinutes {
                self.walkingMinutes = refined
                self.syncAppGroupSnapshot()
            }
        }
    }

    /// Opens native Apple Maps directly in Walking Directions mode to the given garbage truck stop.
    func openAppleMapsWalkingNavigation(to stop: TrashStop) {
        triggerHaptic(.light)
        let coordinate = CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude)
        let placemark = MKPlacemark(coordinate: coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = "\(stop.name)（垃圾車 \(stop.arrivalTime)）"
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking
        ])
    }

    func toggleFavorite(_ stop: TrashStop) {
        triggerHaptic(.medium)
        if favoriteStopIDs.contains(stop.id) {
            favoriteStopIDs.remove(stop.id)
        } else {
            favoriteStopIDs.insert(stop.id)
        }
        AppGroupStore.shared.favoriteStopIDs = favoriteStopIDs
        syncAppGroupSnapshot()
    }

    func toggleReminder(for stop: TrashStop) async {
        triggerHaptic(.medium)
        if enabledReminderStopIDs.contains(stop.id) {
            notificationManager.removeReminders(for: stop.id)
            enabledReminderStopIDs.remove(stop.id)
        } else {
            let ok = await notificationManager.scheduleReminders(for: stop, leadMinutes: reminderLeadMinutes)
            if ok {
                enabledReminderStopIDs.insert(stop.id)
            }
        }
        syncAppGroupSnapshot()
    }

    func updateReminderLeadMinutes(_ minutes: Int) async {
        reminderLeadMinutes = minutes
        AppGroupStore.shared.reminderLeadMinutes = minutes
        for stop in stops where enabledReminderStopIDs.contains(stop.id) {
            _ = await notificationManager.scheduleReminders(for: stop, leadMinutes: minutes)
        }
        syncAppGroupSnapshot()
    }

    func updateBufferMinutes(_ minutes: Int) {
        bufferMinutes = minutes
        AppGroupStore.shared.bufferMinutes = minutes
        syncAppGroupSnapshot()
    }

    func toggleLiveActivity() async {
        triggerHaptic(.medium)
        guard let stop = selectedStop, let info = selectedArrivalInfo else { return }
        if liveActivityManager.activeStopID == stop.id {
            await liveActivityManager.stopAll()
        } else {
            await liveActivityManager.start(
                stop: stop,
                arrivalInfo: info,
                walkingMinutes: walkingMinutes,
                trust: selectedTrust,
                hasSpecialWarning: activeSpecialBanner != nil
            )
        }
    }

    func refreshLiveTrucksIfAppropriate(force: Bool = false) async {
        guard selectedCity.supportsLiveGPS else {
            liveSnapshot = await LiveTruckService.shared.fetchLiveTrucks(for: selectedCity)
            return
        }
        let inWindow = selectedArrivalInfo?.isWithinActiveLiveWindow ?? false
        guard force || inWindow else { return }

        liveSnapshot = await LiveTruckService.shared.fetchLiveTrucks(for: selectedCity)

        if let stop = selectedStop,
           liveActivityManager.activeStopID == stop.id,
           let info = selectedArrivalInfo {
            await liveActivityManager.update(
                arrivalInfo: info,
                trust: selectedTrust,
                hasSpecialWarning: activeSpecialBanner != nil
            )
        }
    }

    // MARK: - Private Helpers

    private func frameCamera(userCoord: CLLocationCoordinate2D?, stops displayStops: [TrashStop]) {
        var coords = displayStops.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        if let userCoord {
            coords.append(userCoord)
        }
        guard !coords.isEmpty else { return }

        var minLat = coords[0].latitude, maxLat = coords[0].latitude
        var minLon = coords[0].longitude, maxLon = coords[0].longitude
        for c in coords {
            minLat = min(minLat, c.latitude)
            maxLat = max(maxLat, c.latitude)
            minLon = min(minLon, c.longitude)
            maxLon = max(maxLon, c.longitude)
        }

        let latSpan = max(0.006, (maxLat - minLat) * 2.1)
        let lonSpan = max(0.006, (maxLon - minLon) * 1.6)
        // Offset center slightly southward so the 5 pins sit nicely in the upper visible half above the Bottom Sheet
        let centerLat = (minLat + maxLat) / 2.0 - latSpan * 0.16
        let centerLon = (minLon + maxLon) / 2.0

        withAnimation(.easeInOut(duration: 0.35)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: centerLat, longitude: centerLon),
                    span: MKCoordinateSpan(latitudeDelta: min(latSpan, 0.12), longitudeDelta: min(lonSpan, 0.12))
                )
            )
        }
    }

    private func startForegroundTimers() {
        stopForegroundTimers()

        minuteTickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self else { break }
                self.now = Date()
            }
        }

        livePollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(AppConfig.livePollIntervalSeconds))
                guard !Task.isCancelled, let self else { break }
                await self.refreshLiveTrucksIfAppropriate(force: false)
            }
        }
    }

    private func stopForegroundTimers() {
        minuteTickTask?.cancel()
        minuteTickTask = nil
        livePollingTask?.cancel()
        livePollingTask = nil
    }

    private func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
    }

    private func syncAppGroupSnapshot() {
        guard let stop = selectedStop else { return }
        let snapshot = PinnedStopSnapshot(
            stop: stop,
            walkingMinutes: walkingMinutes,
            bufferMinutes: bufferMinutes,
            reminderEnabled: enabledReminderStopIDs.contains(stop.id),
            reminderLeadMinutes: reminderLeadMinutes,
            activeAlert: activeSpecialBanner,
            updatedAt: Date()
        )
        AppGroupStore.shared.savePinnedSnapshot(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
