import CoreLocation
import Foundation
import MapKit

/// Battery-first location service:
/// - Automatically requests permission AND awaits authorization on launch (no manual second tap needed!).
/// - NEVER runs continuous background GPS (`startUpdatingLocation`).
/// - Uses single-shot `requestLocation()` with a clean timeout so UI never hangs indoors.
@MainActor
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var locationContinuation: CheckedContinuation<CLLocationCoordinate2D?, Never>?
    private var authContinuation: CheckedContinuation<CLAuthorizationStatus, Never>?

    var authorizationStatus: CLAuthorizationStatus
    var lastCoordinate: CLLocationCoordinate2D?
    var isLocating: Bool = false

    override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// Automatically requests When-In-Use permission if undetermined, waits for the user's response,
    /// and immediately performs a single-shot GPS fix (battery-safe, 0% background drain).
    func requestSingleLocation(timeoutSeconds: Double = 6.0) async -> CLLocationCoordinate2D? {
        var status = manager.authorizationStatus

        if status == .notDetermined {
            status = await withCheckedContinuation { cont in
                self.authContinuation = cont
                self.manager.requestWhenInUseAuthorization()
            }
        }

        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            return nil
        }

        // Reuse fresh location (< 2 min) instantaneously for zero-latency launch
        if let existing = manager.location,
           abs(existing.timestamp.timeIntervalSinceNow) < 120 {
            lastCoordinate = existing.coordinate
            return existing.coordinate
        }

        // Prevent overlapping requestLocation calls
        if locationContinuation != nil {
            return lastCoordinate
        }

        isLocating = true
        defer { isLocating = false }

        return await withCheckedContinuation { cont in
            self.locationContinuation = cont
            self.manager.requestLocation()

            // Timeout safeguard so weak indoor GPS never stalls startup
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeoutSeconds))
                guard let self, let pending = self.locationContinuation else { return }
                self.locationContinuation = nil
                pending.resume(returning: self.lastCoordinate ?? self.manager.location?.coordinate)
            }
        }
    }

    /// Fast heuristic walking time first, refined lazily by MKDirections and cached per stop.
    func cachedOrHeuristicWalkingMinutes(to stop: TrashStop) -> Int {
        if let cached = AppGroupStore.shared.cachedWalkingMinutes(for: stop.id) {
            return cached
        }
        guard let origin = lastCoordinate else { return 3 }
        let meters = ScheduleCalculator.distanceMeters(
            lat1: origin.latitude, lon1: origin.longitude,
            lat2: stop.latitude, lon2: stop.longitude
        )
        return ScheduleCalculator.estimatedWalkingMinutes(distanceMeters: meters)
    }

    func walkingMinutes(to stop: TrashStop) async -> Int {
        if let cached = AppGroupStore.shared.cachedWalkingMinutes(for: stop.id) {
            return cached
        }

        guard let origin = lastCoordinate else {
            return 3
        }

        let straightMeters = ScheduleCalculator.distanceMeters(
            lat1: origin.latitude, lon1: origin.longitude,
            lat2: stop.latitude, lon2: stop.longitude
        )
        let heuristic = ScheduleCalculator.estimatedWalkingMinutes(distanceMeters: straightMeters)

        guard straightMeters <= 3000 else {
            return heuristic
        }

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude)))
        request.transportType = .walking

        do {
            let directions = MKDirections(request: request)
            let response = try await directions.calculateETA()
            let mins = max(1, Int(ceil(response.expectedTravelTime / 60.0)))
            AppGroupStore.shared.saveWalkingMinutes(mins, for: stop.id)
            return mins
        } catch {
            return heuristic
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status != .notDetermined, let cont = self.authContinuation {
                self.authContinuation = nil
                cont.resume(returning: status)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let coord = locations.last?.coordinate
        Task { @MainActor in
            if let coord {
                self.lastCoordinate = coord
            }
            if let cont = self.locationContinuation {
                self.locationContinuation = nil
                cont.resume(returning: coord)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if let cont = self.locationContinuation {
                self.locationContinuation = nil
                cont.resume(returning: self.lastCoordinate ?? self.manager.location?.coordinate)
            }
        }
    }
}
