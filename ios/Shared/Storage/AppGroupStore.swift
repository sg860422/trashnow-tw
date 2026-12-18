import Foundation

/// Lightweight snapshot written by the Main App into the App Group container
/// so Home Screen Widgets, Lock Screen Widgets, and Live Activities stay instant & zero-battery.
public struct PinnedStopSnapshot: Codable, Sendable {
    public let stop: TrashStop
    public let walkingMinutes: Int
    public let bufferMinutes: Int
    public let reminderEnabled: Bool
    public let reminderLeadMinutes: Int
    public let activeAlert: SpecialDayBanner?
    public let updatedAt: Date

    public init(
        stop: TrashStop,
        walkingMinutes: Int,
        bufferMinutes: Int = AppConfig.defaultBufferMinutes,
        reminderEnabled: Bool = false,
        reminderLeadMinutes: Int = AppConfig.defaultReminderMinutes,
        activeAlert: SpecialDayBanner? = nil,
        updatedAt: Date = Date()
    ) {
        self.stop = stop
        self.walkingMinutes = walkingMinutes
        self.bufferMinutes = bufferMinutes
        self.reminderEnabled = reminderEnabled
        self.reminderLeadMinutes = reminderLeadMinutes
        self.activeAlert = activeAlert
        self.updatedAt = updatedAt
    }
}

public final class AppGroupStore: @unchecked Sendable {
    public static let shared = AppGroupStore()

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Keys {
        static let pinnedSnapshot = "trashnow.pinnedSnapshot.v1"
        static let favoriteStopIDs = "trashnow.favoriteStopIDs.v1"
        static let selectedCity = "trashnow.selectedCity.v1"
        static let reminderLeadMinutes = "trashnow.reminderLeadMinutes.v1"
        static let bufferMinutes = "trashnow.bufferMinutes.v1"
        static let enabledReminderStopIDs = "trashnow.enabledReminderStopIDs.v1"
        static let walkingMinutesCache = "trashnow.walkingMinutesCache.v1"
        static let cachedHolidays = "trashnow.cachedHolidays.v1"
    }

    public init(suiteName: String = AppConfig.appGroupID) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    public func savePinnedSnapshot(_ snapshot: PinnedStopSnapshot) {
        if let data = try? encoder.encode(snapshot) {
            defaults.set(data, forKey: Keys.pinnedSnapshot)
        }
    }

    public func loadPinnedSnapshot() -> PinnedStopSnapshot? {
        guard let data = defaults.data(forKey: Keys.pinnedSnapshot) else { return nil }
        return try? decoder.decode(PinnedStopSnapshot.self, from: data)
    }

    public var selectedCity: CityCode {
        get {
            guard let raw = defaults.string(forKey: Keys.selectedCity),
                  let city = CityCode(rawValue: raw) else {
                return .taipei
            }
            return city
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.selectedCity) }
    }

    public var favoriteStopIDs: Set<String> {
        get { Set(defaults.stringArray(forKey: Keys.favoriteStopIDs) ?? []) }
        set { defaults.set(Array(newValue), forKey: Keys.favoriteStopIDs) }
    }

    public var enabledReminderStopIDs: Set<String> {
        get { Set(defaults.stringArray(forKey: Keys.enabledReminderStopIDs) ?? []) }
        set { defaults.set(Array(newValue), forKey: Keys.enabledReminderStopIDs) }
    }

    public var reminderLeadMinutes: Int {
        get {
            let val = defaults.integer(forKey: Keys.reminderLeadMinutes)
            return val > 0 ? val : AppConfig.defaultReminderMinutes
        }
        set { defaults.set(newValue, forKey: Keys.reminderLeadMinutes) }
    }

    public var bufferMinutes: Int {
        get {
            let val = defaults.integer(forKey: Keys.bufferMinutes)
            return val > 0 ? val : AppConfig.defaultBufferMinutes
        }
        set { defaults.set(newValue, forKey: Keys.bufferMinutes) }
    }

    public func cachedWalkingMinutes(for stopID: String) -> Int? {
        let dict = defaults.dictionary(forKey: Keys.walkingMinutesCache) as? [String: Int]
        return dict?[stopID]
    }

    public func saveWalkingMinutes(_ minutes: Int, for stopID: String) {
        var dict = (defaults.dictionary(forKey: Keys.walkingMinutesCache) as? [String: Int]) ?? [:]
        dict[stopID] = minutes
        defaults.set(dict, forKey: Keys.walkingMinutesCache)
    }

    public func saveCachedHolidays(_ holidays: [HolidayRecord]) {
        if let data = try? encoder.encode(holidays) {
            defaults.set(data, forKey: Keys.cachedHolidays)
        }
    }

    public func loadCachedHolidays() -> [HolidayRecord] {
        guard let data = defaults.data(forKey: Keys.cachedHolidays),
              let decoded = try? decoder.decode([HolidayRecord].self, from: data) else {
            return []
        }
        return decoded
    }
}
