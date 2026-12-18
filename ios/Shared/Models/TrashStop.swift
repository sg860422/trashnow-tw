import Foundation

/// Ultra-compact garbage truck stop model matching `backend/etl/schema.py`.
public struct TrashStop: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let city: CityCode
    public let district: String
    public let village: String
    public let name: String
    public let latitude: Double
    public let longitude: Double
    public let lineId: String
    /// Scheduled arrival time in 24h "HH:mm" format.
    public let arrivalTime: String
    /// Optional scheduled departure time in 24h "HH:mm" format.
    public let leaveTime: String?
    public let garbageDays: WeekdayMask
    public let recycleDays: WeekdayMask
    public let foodWasteDays: WeekdayMask
    public let supportsLiveGPS: Bool
    /// Precomputed arrival time in minutes since 00:00 (or -1 if invalid) for O(1) filtering across 26k+ stops.
    public let arrivalTotalMinutes: Int
    /// Precomputed departure time in minutes since 00:00 (or -1 if unknown).
    public let leaveTotalMinutes: Int

    enum CodingKeys: String, CodingKey {
        case id
        case city = "c"
        case district = "d"
        case village = "v"
        case name = "n"
        case latitude = "la"
        case longitude = "lo"
        case lineId = "l"
        case arrivalTime = "a"
        case leaveTime = "lv"
        case garbageDays = "gd"
        case recycleDays = "rd"
        case foodWasteDays = "fd"
        case supportsLiveGPS = "gps"
    }

    public init(
        id: String,
        city: CityCode,
        district: String,
        village: String,
        name: String,
        latitude: Double,
        longitude: Double,
        lineId: String,
        arrivalTime: String,
        leaveTime: String? = nil,
        garbageDays: WeekdayMask = .standardFiveDay,
        recycleDays: WeekdayMask = .standardFiveDay,
        foodWasteDays: WeekdayMask = .standardFiveDay,
        supportsLiveGPS: Bool = false
    ) {
        self.id = id
        self.city = city
        self.district = district
        self.village = village
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.lineId = lineId
        self.arrivalTime = arrivalTime
        self.leaveTime = leaveTime
        self.garbageDays = garbageDays
        self.recycleDays = recycleDays
        self.foodWasteDays = foodWasteDays
        self.supportsLiveGPS = supportsLiveGPS
        self.arrivalTotalMinutes = Self.parseTotalMinutes(arrivalTime)
        self.leaveTotalMinutes = leaveTime.map(Self.parseTotalMinutes) ?? -1
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        city = try c.decode(CityCode.self, forKey: .city)
        district = try c.decodeIfPresent(String.self, forKey: .district) ?? ""
        village = try c.decodeIfPresent(String.self, forKey: .village) ?? ""
        name = try c.decode(String.self, forKey: .name)
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        lineId = try c.decodeIfPresent(String.self, forKey: .lineId) ?? ""
        arrivalTime = try c.decode(String.self, forKey: .arrivalTime)
        leaveTime = try c.decodeIfPresent(String.self, forKey: .leaveTime)
        garbageDays = try c.decodeIfPresent(WeekdayMask.self, forKey: .garbageDays) ?? .standardFiveDay
        recycleDays = try c.decodeIfPresent(WeekdayMask.self, forKey: .recycleDays) ?? .standardFiveDay
        foodWasteDays = try c.decodeIfPresent(WeekdayMask.self, forKey: .foodWasteDays) ?? .standardFiveDay
        supportsLiveGPS = try c.decodeIfPresent(Bool.self, forKey: .supportsLiveGPS) ?? city.supportsLiveGPS
        arrivalTotalMinutes = Self.parseTotalMinutes(arrivalTime)
        leaveTotalMinutes = leaveTime.map(Self.parseTotalMinutes) ?? -1
    }

    private static func parseTotalMinutes(_ text: String) -> Int {
        let parts = text.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]), (0...23).contains(h),
              let m = Int(parts[1]), (0...59).contains(m) else {
            return -1
        }
        return h * 60 + m
    }

    public var arrivalHourMinute: (hour: Int, minute: Int)? {
        guard arrivalTotalMinutes >= 0 else { return nil }
        return (arrivalTotalMinutes / 60, arrivalTotalMinutes % 60)
    }

    /// Stay duration in minutes when official departure time is available (e.g. Taipei 99.7% coverage).
    public var stayDurationMinutes: Int? {
        guard arrivalTotalMinutes >= 0, leaveTotalMinutes >= 0 else { return nil }
        var diff = leaveTotalMinutes - arrivalTotalMinutes
        if diff < 0 { diff += 1440 }
        return (diff > 0 && diff <= 360) ? diff : nil
    }

    /// True for generous fixed/long-stay stops (>= 15 minutes).
    public var isLongStay: Bool {
        (stayDurationMinutes ?? 0) >= 15
    }

    public var locationSubtitle: String {
        let pieces = [city.displayName, district, village].filter { !$0.isEmpty }
        return pieces.joined(separator: " ")
    }
}
