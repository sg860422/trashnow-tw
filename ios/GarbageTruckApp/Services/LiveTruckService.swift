import Foundation

/// Fetches normalized live GPS truck coordinates and NCDR typhoon alerts from our zero-cost Cloudflare Worker.
actor LiveTruckService {
    static let shared = LiveTruckService()

    private let decoder = JSONDecoder()

    func fetchLiveTrucks(for city: CityCode) async -> LiveTruckResponse {
        guard city.supportsLiveGPS else {
            return LiveTruckResponse(
                city: city.rawValue,
                liveSupported: false,
                fetchedAt: Date().timeIntervalSince1970,
                trucks: [],
                note: "\(city.displayName)環保局未公開即時車機 GPS，目前使用表定時刻預估。"
            )
        }

        guard let workerBase = AppConfig.workerBaseURL else {
            return LiveTruckResponse(
                city: city.rawValue,
                liveSupported: false,
                fetchedAt: Date().timeIntervalSince1970,
                trucks: [],
                note: "尚未設定 Cloudflare Worker 網址，目前以官方表定時刻運作。"
            )
        }

        let url = workerBase.appendingPathComponent("live/\(city.rawValue)")
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            return try decoder.decode(LiveTruckResponse.self, from: data)
        } catch {
            return LiveTruckResponse(
                city: city.rawValue,
                liveSupported: true,
                fetchedAt: Date().timeIntervalSince1970,
                trucks: [],
                note: "即時訊號暫時不穩，已自動退回表定時刻預估。"
            )
        }
    }

    func fetchAlerts() async -> [SpecialAlert] {
        guard let workerBase = AppConfig.workerBaseURL else { return [] }
        let url = workerBase.appendingPathComponent("alerts")
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            let payload = try decoder.decode(AlertsResponse.self, from: data)
            return payload.alerts
        } catch {
            return []
        }
    }

    /// Evaluates transparent DataSourceTrust for a given stop so users always know whether they see live GPS or schedule estimate.
    nonisolated func evaluateTrust(for stop: TrashStop, snapshot: LiveTruckResponse?, now: Date = Date()) -> DataSourceTrust {
        guard let snapshot, snapshot.liveSupported else {
            return .scheduledEstimate(reason: snapshot?.note ?? "此縣市採用表定時刻預估")
        }

        // Match truck on same route or within 1.5 km of this stop
        let matchedTruck = snapshot.trucks.first(where: { !$0.lineId.isEmpty && $0.lineId == stop.lineId })
            ?? snapshot.trucks.min(by: { a, b in
                let da = ScheduleCalculator.distanceMeters(lat1: stop.latitude, lon1: stop.longitude, lat2: a.lat, lon2: a.lng)
                let db = ScheduleCalculator.distanceMeters(lat1: stop.latitude, lon1: stop.longitude, lat2: b.lat, lon2: b.lng)
                return da < db
            }).flatMap { nearest in
                let dist = ScheduleCalculator.distanceMeters(lat1: stop.latitude, lon1: stop.longitude, lat2: nearest.lat, lon2: nearest.lng)
                return dist <= 1500 ? nearest : nil
            }

        guard let truck = matchedTruck else {
            return .scheduledEstimate(reason: "目前路線尚未發車或車機訊號暫無回報")
        }

        let age = max(1, Int(now.timeIntervalSince(snapshot.fetchedDate)))
        if age > 300 {
            return .scheduledEstimate(reason: "車機訊號逾 5 分鐘未更新，暫以表定時刻預估")
        }
        return .liveGPS(secondsAgo: age, truckLocation: truck.location.isEmpty ? nil : truck.location)
    }
}
