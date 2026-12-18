import Foundation
import UserNotifications

/// 100% on-device Local Notification scheduler (`UNCalendarNotificationTrigger`).
/// Zero server cost, zero background battery drain, and immune to iOS Low Power Mode push drops.
@MainActor
@Observable
final class NotificationManager {
    static let shared = NotificationManager()

    var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private let center = UNUserNotificationCenter.current()

    func refreshStatus() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshStatus()
            return granted
        } catch {
            return false
        }
    }

    /// Schedules weekly recurring local notifications for every active collection weekday of `stop`,
    /// automatically embedding that weekday's exact recycling classification in the notification body!
    func scheduleReminders(for stop: TrashStop, leadMinutes: Int) async -> Bool {
        if authorizationStatus == .notDetermined {
            let granted = await requestAuthorization()
            if !granted { return false }
        } else if authorizationStatus != .authorized && authorizationStatus != .provisional {
            return false
        }

        removeReminders(for: stop.id)

        guard let hm = stop.arrivalHourMinute else { return false }
        let totalMinutes = hm.hour * 60 + hm.minute - leadMinutes
        let triggerHour = ((totalMinutes % 1440) + 1440) % 1440 / 60
        let triggerMinute = ((totalMinutes % 1440) + 1440) % 1440 % 60
        let dayShift = totalMinutes < 0 ? -1 : 0

        let calendar = Calendar.taipei
        let referenceMonday = nextDate(matchingCalendarWeekday: 2, calendar: calendar)

        for weekday in stop.garbageDays.calendarWeekdays {
            var adjustedWeekday = weekday + dayShift
            if adjustedWeekday < 1 { adjustedWeekday = 7 }

            // Compute recycling classification for this specific weekday
            let offsetFromMonday = (weekday == 1) ? 6 : (weekday - 2)
            let sampleDate = calendar.date(byAdding: .day, value: offsetFromMonday, to: referenceMonday) ?? Date()
            let daySummary = RecyclingRuleEngine.summary(for: stop, on: sampleDate, calendar: calendar)

            let content = UNMutableNotificationContent()
            content.title = "垃圾車 \(leadMinutes) 分鐘後到達"
            content.subtitle = "\(stop.name)（表定 \(stop.arrivalTime)）"
            if daySummary.hasRecycling {
                content.body = "♻️ 今日回收：\(daySummary.recycleTitle)（\(daySummary.recycleSubtitle)）"
            } else {
                content.body = "🗑️ 今日僅收一般垃圾（無資源回收車）"
            }
            content.sound = .default

            var triggerComponents = DateComponents()
            triggerComponents.timeZone = TimeZone(identifier: "Asia/Taipei")
            triggerComponents.weekday = adjustedWeekday
            triggerComponents.hour = triggerHour
            triggerComponents.minute = triggerMinute

            let trigger = UNCalendarNotificationTrigger(dateMatching: triggerComponents, repeats: true)
            let identifier = reminderIdentifier(stopID: stop.id, weekday: weekday)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }

        var enabled = AppGroupStore.shared.enabledReminderStopIDs
        enabled.insert(stop.id)
        AppGroupStore.shared.enabledReminderStopIDs = enabled
        return true
    }

    func removeReminders(for stopID: String) {
        let ids = (1...7).map { reminderIdentifier(stopID: stopID, weekday: $0) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        var enabled = AppGroupStore.shared.enabledReminderStopIDs
        enabled.remove(stopID)
        AppGroupStore.shared.enabledReminderStopIDs = enabled
    }

    private func reminderIdentifier(stopID: String, weekday: Int) -> String {
        "trashnow.reminder.\(stopID).w\(weekday)"
    }

    private func nextDate(matchingCalendarWeekday weekday: Int, calendar: Calendar) -> Date {
        let comps = DateComponents(weekday: weekday)
        return calendar.nextDate(after: Date(), matching: comps, matchingPolicy: .nextTime) ?? Date()
    }
}
