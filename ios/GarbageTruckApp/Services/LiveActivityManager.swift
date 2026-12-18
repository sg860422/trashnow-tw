import ActivityKit
import Foundation

/// Manages the Dynamic Island & Lock Screen Live Activity lifecycle.
/// User-triggered before heading downstairs; automatically ends after arrival to preserve battery.
@MainActor
@Observable
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    var activeStopID: String?
    private var currentActivity: Activity<TruckActivityAttributes>?

    var isTrackingActive: Bool {
        currentActivity != nil
    }

    func restoreExistingActivityIfAny() {
        if let existing = Activity<TruckActivityAttributes>.activities.first {
            currentActivity = existing
            activeStopID = existing.attributes.stopID
        } else {
            currentActivity = nil
            activeStopID = nil
        }
    }

    func start(
        stop: TrashStop,
        arrivalInfo: NextArrivalInfo,
        walkingMinutes: Int,
        trust: DataSourceTrust,
        hasSpecialWarning: Bool
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        await stopAll()

        let attributes = TruckActivityAttributes(
            stopID: stop.id,
            stopName: stop.name,
            cityDisplayName: stop.city.shortName,
            walkingMinutes: walkingMinutes
        )

        let displaySummary = arrivalInfo.isToday
            ? arrivalInfo.collectionSummary
            : (arrivalInfo.tomorrowPreview ?? arrivalInfo.collectionSummary)

        let state = TruckActivityAttributes.ContentState(
            estimatedArrival: arrivalInfo.arrivalDate,
            suggestedDeparture: arrivalInfo.suggestedDepartureDate,
            recycleHeadline: displaySummary.recycleTitle,
            recycleDetail: displaySummary.recycleSubtitle,
            isLiveGPS: trust.isLive,
            statusLine: trust.badgeText,
            hasSpecialWarning: hasSpecialWarning
        )

        let staleDate = arrivalInfo.arrivalDate.addingTimeInterval(10 * 60)
        let content = ActivityContent(state: state, staleDate: staleDate)

        do {
            let activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            currentActivity = activity
            activeStopID = stop.id
        } catch {
            currentActivity = nil
            activeStopID = nil
        }
    }

    func update(
        arrivalInfo: NextArrivalInfo,
        trust: DataSourceTrust,
        hasSpecialWarning: Bool
    ) async {
        guard let activity = currentActivity else { return }

        let displaySummary = arrivalInfo.isToday
            ? arrivalInfo.collectionSummary
            : (arrivalInfo.tomorrowPreview ?? arrivalInfo.collectionSummary)

        let state = TruckActivityAttributes.ContentState(
            estimatedArrival: arrivalInfo.arrivalDate,
            suggestedDeparture: arrivalInfo.suggestedDepartureDate,
            recycleHeadline: displaySummary.recycleTitle,
            recycleDetail: displaySummary.recycleSubtitle,
            isLiveGPS: trust.isLive,
            statusLine: trust.badgeText,
            hasSpecialWarning: hasSpecialWarning
        )

        await activity.update(ActivityContent(state: state, staleDate: arrivalInfo.arrivalDate.addingTimeInterval(10 * 60)))
    }

    func stopAll() async {
        for activity in Activity<TruckActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        currentActivity = nil
        activeStopID = nil
    }

    /// Synchronously ends all active Live Activities during app termination (`applicationWillTerminate` /
    /// discarded scene session) before iOS tears down the process. Uses a detached task + semaphore so it
    /// never deadlocks `@MainActor` while waiting for ActivityKit XPC completion.
    nonisolated static func endAllActivitiesSynchronously(timeout: TimeInterval = 2.0) {
        guard !Activity<TruckActivityAttributes>.activities.isEmpty else { return }

        let semaphore = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            for activity in Activity<TruckActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + timeout)
    }
}
