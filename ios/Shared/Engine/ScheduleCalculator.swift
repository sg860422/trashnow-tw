import Foundation

public struct NextArrivalInfo: Sendable {
    public let arrivalDate: Date
    public let suggestedDepartureDate: Date
    public let isToday: Bool
    public let isPassedToday: Bool
    public let collectionSummary: DayCollectionSummary
    public let tomorrowPreview: DayCollectionSummary?
    /// True when the current time is within [-30 min, +15 min] of today's scheduled arrival (triggers live GPS polling).
    public let isWithinActiveLiveWindow: Bool
}

public struct WeeklyScheduleRow: Identifiable, Hashable, Sendable {
    public let id: Int // 1 (Mon) ... 7 (Sun)
    public let weekdayLabel: String
    public let isToday: Bool
    public let summary: DayCollectionSummary
}

public enum ScheduleCalculator {

    /// Computes the next arrival date, recommended departure time (arrival - walking - buffer),
    /// today's recycling classification, and tomorrow's preview if today is over or a rest day.
    public static func nextArrival(
        for stop: TrashStop,
        now: Date = Date(),
        walkingMinutes: Int = 3,
        bufferMinutes: Int = AppConfig.defaultBufferMinutes,
        resolver: SpecialScheduleResolver = SpecialScheduleResolver(),
        calendar: Calendar = .taipei
    ) -> NextArrivalInfo {
        let todayBanner = resolver.banner(for: stop.city, on: now, calendar: calendar)
        let todaySummary = RecyclingRuleEngine.summary(for: stop, on: now, specialOverride: todayBanner, calendar: calendar)
        let hm = stop.arrivalHourMinute ?? (19, 30)

        var todayArrival: Date?
        if todaySummary.isCollectionDay {
            todayArrival = makeDate(onSameDayAs: now, hour: hm.hour, minute: hm.minute, calendar: calendar)
        }

        let passedToday: Bool
        if let ta = todayArrival {
            // Allow 10 minutes grace window after scheduled arrival before switching to next day
            passedToday = now.timeIntervalSince(ta) > 10 * 60
        } else {
            passedToday = false
        }

        let activeWindow: Bool
        if let ta = todayArrival {
            let delta = ta.timeIntervalSince(now)
            activeWindow = delta <= 30 * 60 && delta >= -15 * 60
        } else {
            activeWindow = false
        }

        if let ta = todayArrival, !passedToday {
            let leadSeconds = TimeInterval((max(0, walkingMinutes) + max(0, bufferMinutes)) * 60)
            let depart = ta.addingTimeInterval(-leadSeconds)
            return NextArrivalInfo(
                arrivalDate: ta,
                suggestedDepartureDate: depart,
                isToday: true,
                isPassedToday: false,
                collectionSummary: todaySummary,
                tomorrowPreview: nil,
                isWithinActiveLiveWindow: activeWindow
            )
        }

        // Otherwise search forward 1...7 days for the next valid collection day
        for offset in 1...7 {
            guard let candidateDay = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let banner = resolver.banner(for: stop.city, on: candidateDay, calendar: calendar)
            let candidateSummary = RecyclingRuleEngine.summary(for: stop, on: candidateDay, specialOverride: banner, calendar: calendar)
            if candidateSummary.isCollectionDay,
               let nextDate = makeDate(onSameDayAs: candidateDay, hour: hm.hour, minute: hm.minute, calendar: calendar) {
                let leadSeconds = TimeInterval((max(0, walkingMinutes) + max(0, bufferMinutes)) * 60)
                return NextArrivalInfo(
                    arrivalDate: nextDate,
                    suggestedDepartureDate: nextDate.addingTimeInterval(-leadSeconds),
                    isToday: false,
                    isPassedToday: passedToday,
                    collectionSummary: todaySummary,
                    tomorrowPreview: candidateSummary,
                    isWithinActiveLiveWindow: false
                )
            }
        }

        // Fallback if all 7 days are suspended
        let fallbackDate = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return NextArrivalInfo(
            arrivalDate: fallbackDate,
            suggestedDepartureDate: fallbackDate,
            isToday: false,
            isPassedToday: passedToday,
            collectionSummary: todaySummary,
            tomorrowPreview: nil,
            isWithinActiveLiveWindow: false
        )
    }

    /// Generates the full Monday–Sunday weekly schedule for the expanded bottom sheet.
    public static func weeklySchedule(
        for stop: TrashStop,
        referenceDate: Date = Date(),
        calendar: Calendar = .taipei
    ) -> [WeeklyScheduleRow] {
        let todayMask = WeekdayMask.from(date: referenceDate, calendar: calendar)
        // Find Monday of the current week
        let weekday = calendar.component(.weekday, from: referenceDate) // 1=Sun, 2=Mon...
        let daysFromMonday = (weekday == 1) ? 6 : (weekday - 2)
        guard let mondayDate = calendar.date(byAdding: .day, value: -daysFromMonday, to: referenceDate) else {
            return []
        }

        let labels = ["週一", "週二", "週三", "週四", "週五", "週六", "週日"]
        return (0..<7).compactMap { idx in
            guard let dayDate = calendar.date(byAdding: .day, value: idx, to: mondayDate) else { return nil }
            let mask = WeekdayMask.from(date: dayDate, calendar: calendar)
            let summary = RecyclingRuleEngine.summary(for: stop, on: dayDate, calendar: calendar)
            return WeeklyScheduleRow(
                id: idx + 1,
                weekdayLabel: labels[idx],
                isToday: mask == todayMask,
                summary: summary
            )
        }
    }

    /// Pure-Swift Haversine distance (meters) — zero CoreLocation dependency.
    public static func distanceMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6_371_000.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return r * c
    }

    /// Fast heuristic walking minutes (75 m/min urban walking speed) used before or offline from MKDirections.
    public static func estimatedWalkingMinutes(distanceMeters: Double) -> Int {
        max(1, min(60, Int(ceil(distanceMeters / 75.0))))
    }

    public static func formatTimeHHmm(_ date: Date, calendar: Calendar = .taipei) -> String {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
    }

    public static func formatCountdown(from now: Date, to target: Date) -> String {
        let seconds = Int(target.timeIntervalSince(now))
        if seconds <= 0 {
            return "即將到達"
        }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours >= 24 {
            let days = hours / 24
            return "\(days) 天後"
        }
        if hours > 0 {
            return "\(hours) 小時 \(minutes) 分"
        }
        return "\(max(1, minutes)) 分鐘"
    }

    private static func makeDate(onSameDayAs day: Date, hour: Int, minute: Int, calendar: Calendar) -> Date? {
        var comps = calendar.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps)
    }
}
