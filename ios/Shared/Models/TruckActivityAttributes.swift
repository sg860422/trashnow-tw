import Foundation

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

public struct TruckActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public let estimatedArrival: Date
        public let suggestedDeparture: Date
        public let recycleHeadline: String
        public let recycleDetail: String
        public let isLiveGPS: Bool
        public let statusLine: String
        public let hasSpecialWarning: Bool

        public init(
            estimatedArrival: Date,
            suggestedDeparture: Date,
            recycleHeadline: String,
            recycleDetail: String,
            isLiveGPS: Bool,
            statusLine: String,
            hasSpecialWarning: Bool = false
        ) {
            self.estimatedArrival = estimatedArrival
            self.suggestedDeparture = suggestedDeparture
            self.recycleHeadline = recycleHeadline
            self.recycleDetail = recycleDetail
            self.isLiveGPS = isLiveGPS
            self.statusLine = statusLine
            self.hasSpecialWarning = hasSpecialWarning
        }
    }

    public let stopID: String
    public let stopName: String
    public let cityDisplayName: String
    public let walkingMinutes: Int

    public init(stopID: String, stopName: String, cityDisplayName: String, walkingMinutes: Int) {
        self.stopID = stopID
        self.stopName = stopName
        self.cityDisplayName = cityDisplayName
        self.walkingMinutes = walkingMinutes
    }
}
#endif
