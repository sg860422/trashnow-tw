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
/// Proactively warns up to 7 days in advance for major holiday collection changes (e.g. Lunar New Year).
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

        // 3. Proactive 7-day advance heads-up for major schedule adjustments / suspensions (e.g. Lunar New Year)
        for daysAhead in 1...7 {
            guard let futureDate = calendar.date(byAdding: .day, value: daysAhead, to: date) else { continue }
            let futureISO = Self.isoDateString(from: futureDate, calendar: calendar)

            if let futureAlert = liveAlerts.first(where: { $0.applies(to: city) && $0.effectiveDate == futureISO }) {
                let prefix = daysAhead == 1 ? "明日" : "\(daysAhead) 天後"
                return SpecialDayBanner(
                    title: "\(prefix)臨時清運公告：\(futureAlert.title)",
                    shortTag: "\(prefix)異動",
                    message: futureAlert.message,
                    severity: .warning,
                    sourceUrl: URL(string: futureAlert.sourceUrl) ?? city.officialEPAURL
                )
            }

            if let futureHoliday = holidays.first(where: { $0.date == futureISO && $0.collectionStatus != .notice }) {
                let prefix = daysAhead == 1 ? "明日" : "\(daysAhead) 天後"
                return SpecialDayBanner(
                    title: "\(prefix)「\(futureHoliday.name)」清運異動預告",
                    shortTag: "\(prefix)異動",
                    message: futureHoliday.advice,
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
