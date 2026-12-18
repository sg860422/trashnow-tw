import Foundation

public struct SpecialDayBanner: Codable, Hashable, Sendable {
    public let title: String
    public let shortTag: String
    public let message: String
    public let severity: AlertSeverity
    public let sourceUrl: URL?

    public init(title: String, shortTag: String, message: String, severity: AlertSeverity, sourceUrl: URL? = nil) {
        self.title = title
        self.shortTag = shortTag
        self.message = message
        self.severity = severity
        self.sourceUrl = sourceUrl
    }
}

/// Resolves real-time NCDR typhoon work-stoppage alerts + Taiwan national/Lunar New Year holidays.
public struct SpecialScheduleResolver: Sendable {
    public let holidays: [HolidayRecord]
    public let liveAlerts: [SpecialAlert]

    public init(holidays: [HolidayRecord] = [], liveAlerts: [SpecialAlert] = []) {
        self.holidays = holidays
        self.liveAlerts = liveAlerts
    }

    public func banner(for city: CityCode, on date: Date, calendar: Calendar = .taipei) -> SpecialDayBanner? {
        let iso = Self.isoDateString(from: date, calendar: calendar)

        // 1. Highest priority: Active Typhoon / Natural Disaster Work-Stoppage alert for this city
        if let alert = liveAlerts.first(where: { $0.applies(to: city) && $0.effectiveDate == iso }) {
            return SpecialDayBanner(
                title: alert.title,
                shortTag: alert.severity == .suspended ? "停班課警戒" : "清運異動",
                message: alert.message,
                severity: alert.severity,
                sourceUrl: URL(string: alert.sourceUrl) ?? city.officialEPAURL
            )
        }

        // 2. Same-day National Holiday / Lunar New Year record
        if let holiday = holidays.first(where: { $0.date == iso }) {
            let severity: AlertSeverity
            let shortTag: String
            switch holiday.collectionStatus {
            case .suspended:
                severity = .suspended
                shortTag = "節日停收"
            case .adjusted:
                severity = .warning
                shortTag = "清運調整"
            case .notice:
                severity = .info
                shortTag = "國定假日"
            }
            return SpecialDayBanner(
                title: "今日適逢「\(holiday.name)」",
                shortTag: shortTag,
                message: holiday.advice,
                severity: severity,
                sourceUrl: city.officialEPAURL
            )
        }

        // 3. Proactive 1-day advance heads-up if tomorrow is Lunar New Year suspended/adjusted
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: date) {
            let tomorrowISO = Self.isoDateString(from: tomorrow, calendar: calendar)
            if let tomorrowHoliday = holidays.first(where: { $0.date == tomorrowISO && $0.collectionStatus != .notice }) {
                return SpecialDayBanner(
                    title: "明日「\(tomorrowHoliday.name)」清運異動預告",
                    shortTag: "明日異動",
                    message: tomorrowHoliday.advice,
                    severity: .warning,
                    sourceUrl: city.officialEPAURL
                )
            }
        }

        return nil
    }

    public static func isoDateString(from date: Date, calendar: Calendar = .taipei) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
