import Foundation

public enum CollectionHolidayStatus: String, Codable, Sendable {
    case suspended
    case adjusted
    case notice
}

public struct HolidayRecord: Codable, Identifiable, Hashable, Sendable {
    public var id: String { date }
    /// ISO date string "YYYY-MM-DD" in Asia/Taipei timezone.
    public let date: String
    public let name: String
    public let isHoliday: Bool
    public let collectionStatus: CollectionHolidayStatus
    public let advice: String

    public init(date: String, name: String, isHoliday: Bool, collectionStatus: CollectionHolidayStatus, advice: String) {
        self.date = date
        self.name = name
        self.isHoliday = isHoliday
        self.collectionStatus = collectionStatus
        self.advice = advice
    }
}

public enum AlertSeverity: String, Codable, Sendable {
    case suspended
    case warning
    case info
}

public struct SpecialAlert: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    /// Either `"all"` or a `CityCode.rawValue`.
    public let city: String
    public let severity: AlertSeverity
    public let title: String
    public let message: String
    public let effectiveDate: String
    public let sourceUrl: String

    public init(
        id: String,
        city: String,
        severity: AlertSeverity,
        title: String,
        message: String,
        effectiveDate: String,
        sourceUrl: String
    ) {
        self.id = id
        self.city = city
        self.severity = severity
        self.title = title
        self.message = message
        self.effectiveDate = effectiveDate
        self.sourceUrl = sourceUrl
    }

    public func applies(to cityCode: CityCode) -> Bool {
        city == "all" || city == cityCode.rawValue
    }
}

public struct AlertsResponse: Codable, Sendable {
    public let fetchedAt: TimeInterval
    public let alerts: [SpecialAlert]
}
