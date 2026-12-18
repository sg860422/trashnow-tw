import Foundation

/// Compact 7-bit weekday bitmask matching `backend/etl/schema.py`.
/// bit 0 = Monday ... bit 6 = Sunday.
public struct WeekdayMask: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let monday    = WeekdayMask(rawValue: 1 << 0)
    public static let tuesday   = WeekdayMask(rawValue: 1 << 1)
    public static let wednesday = WeekdayMask(rawValue: 1 << 2)
    public static let thursday  = WeekdayMask(rawValue: 1 << 3)
    public static let friday    = WeekdayMask(rawValue: 1 << 4)
    public static let saturday  = WeekdayMask(rawValue: 1 << 5)
    public static let sunday    = WeekdayMask(rawValue: 1 << 6)

    /// Standard Taiwan 5-day collection schedule (Mon, Tue, Thu, Fri, Sat).
    public static let standardFiveDay: WeekdayMask = [.monday, .tuesday, .thursday, .friday, .saturday]
    public static let allDays: WeekdayMask = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(Int.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Converts Foundation `Calendar.component(.weekday, from:)` (1 = Sun, 2 = Mon ... 7 = Sat) into `WeekdayMask`.
    public static func from(date: Date, calendar: Calendar = .taipei) -> WeekdayMask {
        let weekday = calendar.component(.weekday, from: date)
        return fromCalendarWeekday(weekday)
    }

    public static func fromCalendarWeekday(_ weekday: Int) -> WeekdayMask {
        switch weekday {
        case 1: return .sunday
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        case 7: return .saturday
        default: return []
        }
    }

    /// Corresponding Foundation Calendar weekday values (1 = Sun ... 7 = Sat) for `UNCalendarNotificationTrigger`.
    public var calendarWeekdays: [Int] {
        var result: [Int] = []
        if contains(.sunday) { result.append(1) }
        if contains(.monday) { result.append(2) }
        if contains(.tuesday) { result.append(3) }
        if contains(.wednesday) { result.append(4) }
        if contains(.thursday) { result.append(5) }
        if contains(.friday) { result.append(6) }
        if contains(.saturday) { result.append(7) }
        return result
    }

    public var chineseShortSummary: String {
        let ordered: [(WeekdayMask, String)] = [
            (.monday, "一"), (.tuesday, "二"), (.wednesday, "三"),
            (.thursday, "四"), (.friday, "五"), (.saturday, "六"), (.sunday, "日")
        ]
        let names = ordered.compactMap { contains($0.0) ? $0.1 : nil }
        return names.isEmpty ? "無" : "週" + names.joined(separator: "、")
    }
}

public extension Calendar {
    /// Asia/Taipei Gregorian calendar so all schedules remain accurate even if the user's device timezone changes.
    static var taipei: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Taipei") ?? .current
        cal.locale = Locale(identifier: "zh_Hant_TW")
        return cal
    }
}
