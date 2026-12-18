import Foundation

public struct LiveTruck: Codable, Identifiable, Hashable, Sendable {
    public var id: String { "\(lineId)-\(car)" }
    public let lineId: String
    public let car: String
    public let lat: Double
    public let lng: Double
    public let location: String
    public let reportedAt: String

    public init(lineId: String, car: String, lat: Double, lng: Double, location: String, reportedAt: String) {
        self.lineId = lineId
        self.car = car
        self.lat = lat
        self.lng = lng
        self.location = location
        self.reportedAt = reportedAt
    }
}

public struct LiveTruckResponse: Codable, Sendable {
    public let city: String
    public let liveSupported: Bool
    public let fetchedAt: TimeInterval
    public let trucks: [LiveTruck]
    public let note: String?

    public init(city: String, liveSupported: Bool, fetchedAt: TimeInterval, trucks: [LiveTruck], note: String? = nil) {
        self.city = city
        self.liveSupported = liveSupported
        self.fetchedAt = fetchedAt
        self.trucks = trucks
        self.note = note
    }

    public var fetchedDate: Date {
        Date(timeIntervalSince1970: fetchedAt)
    }
}

public enum DataSourceTrust: Hashable, Sendable {
    case liveGPS(secondsAgo: Int, truckLocation: String?)
    case scheduledEstimate(reason: String)

    public var badgeText: String {
        switch self {
        case .liveGPS(let secondsAgo, _):
            if secondsAgo < 60 {
                return "即時 GPS・\(max(1, secondsAgo)) 秒前更新"
            } else {
                return "即時 GPS・\(secondsAgo / 60) 分鐘前更新"
            }
        case .scheduledEstimate:
            return "表定時刻預估（非即時定位）"
        }
    }

    public var isLive: Bool {
        if case .liveGPS = self { return true }
        return false
    }
}
