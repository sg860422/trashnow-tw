import CoreLocation
import Foundation
import MapKit

/// Battery-first location service:
/// NEVER runs continuous background GPS updates (`startUpdatingLocation`).
/// Uses single-shot `requestLocation()` only when the user opens the app or taps "locate me".
@MainActor
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D?, Never>?

    var authorizationStatus: CLAuthorizationStatus
    var lastCoordinate: CLLocationCoordinate2D?

    override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestSingleLocation() async -> CLLocationCoordinate2D? {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
            return nil
        case .denied, .restricted:
            return nil
        case .authorizedWhenInUse, .authorizedAlways:
            break
        @unknown default:
            return nil
        }

        if let existing = manager.location,
           abs(existing.timestamp.timeIntervalSinceNow) < 120 {
            lastCoordinate = existing.coordinate
            return existing.coordinate
        }

        return await withCheckedContinuation { cont in
            self.continuation = cont
            manager.requestLocation()
        }
    }

    /// Computes walking minutes via MKDirections once and caches it locally in AppGroupStore
    /// to prevent repetitive network calls and battery drain.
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

        // Skip MKDirections for very distant stops (> 3 km) to save battery & quota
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
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let coord = locations.last?.coordinate
        Task { @MainActor in
            if let coord {
                self.lastCoordinate = coord
            }
            self.continuation?.resume(returning: coord)
            self.continuation = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.continuation?.resume(returning: self.lastCoordinate)
            self.continuation = nil
        }
    }
}
