import CoreLocation
import Foundation
import MapKit
import SwiftUI
import WidgetKit

@MainActor
@Observable
final class AppViewModel {
    // MARK: - Core State
    var selectedCity: CityCode = AppGroupStore.shared.selectedCity
    var stops: [TrashStop] = []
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

    var nearbyAlternativeStops: [(stop: TrashStop, meters: Double)] {
        guard let current = selectedStop else { return [] }
        return stops
            .filter { $0.id != current.id }
            .map { stop in
                let d = ScheduleCalculator.distanceMeters(
                    lat1: current.latitude, lon1: current.longitude,
                    lat2: stop.latitude, lon2: stop.longitude
                )
                return (stop, d)
            }
            .sorted { $0.meters < $1.meters }
            .prefix(5)
            .map { $0 }
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        liveActivityManager.restoreExistingActivityIfAny()
        await notificationManager.refreshStatus()

        async let loadedHolidays = CityPackRepository.shared.loadHolidays()
        async let loadedItems = CityPackRepository.shared.loadRecycleItems()
        async let loadedAlerts = LiveTruckService.shared.fetchAlerts()

        holidays = await loadedHolidays
        recycleItems = await loadedItems
        liveAlerts = await loadedAlerts

        await loadCity(selectedCity, preferNearestToUser: favoriteStopIDs.isEmpty)
        startForegroundTimers()
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            now = Date()
            startForegroundTimers()
        case .background, .inactive:
            // Immediately cancel all polling tasks when leaving foreground -> 0% background battery drain
            stopForegroundTimers()
        @unknown default:
            break
        }
    }

    // MARK: - City & Stop Selection

    func loadCity(_ city: CityCode, preferNearestToUser: Bool = false) async {
        isLoadingCity = true
        selectedCity = city
        AppGroupStore.shared.selectedCity = city

        let loaded = await CityPackRepository.shared.loadStops(for: city)
        stops = loaded
        isLoadingCity = false

        var chosen: TrashStop?
        if let fav = loaded.first(where: { favoriteStopIDs.contains($0.id) }) {
            chosen = fav
        } else if preferNearestToUser, let coord = await locationService.requestSingleLocation() {
            chosen = nearestStop(to: coord, in: loaded)
        } else {
            chosen = loaded.first
        }

        if let chosen {
            await selectStop(chosen, centerMap: true)
        }

        await refreshLiveTrucksIfAppropriate(force: true)
    }

    func locateUserAndSelectNearest() async {
        guard let coord = await locationService.requestSingleLocation() else {
            return
        }
        let nearestCity = CityCode.nearest(latitude: coord.latitude, longitude: coord.longitude)
        if nearestCity != selectedCity {
            await loadCity(nearestCity, preferNearestToUser: false)
        }
        if let nearest = nearestStop(to: coord, in: stops) {
            await selectStop(nearest, centerMap: true)
        }
    }

    func selectStop(_ stop: TrashStop, centerMap: Bool = true) async {
        selectedStop = stop
        walkingMinutes = await locationService.walkingMinutes(to: stop)

        if centerMap {
            withAnimation(.easeInOut(duration: 0.35)) {
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude),
                        span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
                    )
                )
            }
        }

        syncAppGroupSnapshot()
    }

    func toggleFavorite(_ stop: TrashStop) {
        if favoriteStopIDs.contains(stop.id) {
            favoriteStopIDs.remove(stop.id)
        } else {
            favoriteStopIDs.insert(stop.id)
        }
        AppGroupStore.shared.favoriteStopIDs = favoriteStopIDs
        syncAppGroupSnapshot()
    }

    func toggleReminder(for stop: TrashStop) async {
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

    private func startForegroundTimers() {
        stopForegroundTimers()

        // Update UI clock once every 30s (lightweight, no 1-second SwiftUI redraw thrashing)
        minuteTickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self else { break }
                self.now = Date()
            }
        }

        // Demand-driven live GPS polling (only fires when city supports GPS & within [-30m, +15m] window)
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

    private func nearestStop(to coord: CLLocationCoordinate2D, in candidates: [TrashStop]) -> TrashStop? {
        candidates.min { a, b in
            let da = ScheduleCalculator.distanceMeters(lat1: coord.latitude, lon1: coord.longitude, lat2: a.latitude, lon2: a.longitude)
            let db = ScheduleCalculator.distanceMeters(lat1: coord.latitude, lon1: coord.longitude, lat2: b.latitude, lon2: b.longitude)
            return da < db
        }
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
