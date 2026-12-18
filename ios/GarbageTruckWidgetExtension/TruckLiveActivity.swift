import ActivityKit
import SwiftUI
import WidgetKit

struct TrashNowLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TruckActivityAttributes.self) { context in
            // Lock Screen / Notification Banner Presentation
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    HStack(spacing: 6) {
                        Image(systemName: "truck.box.fill")
                            .foregroundStyle(.yellow)
                        Text(context.attributes.stopName)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        Circle()
                            .fill(context.state.isLiveGPS ? Color.green : Color.secondary)
                            .frame(width: 6, height: 6)
                        Text(context.state.isLiveGPS ? "即時 GPS" : "表定預估")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("預計到達倒數")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(timerInterval: Date()...max(Date(), context.state.estimatedArrival), countsDown: true)
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("建議出門")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(ScheduleCalculator.formatTimeHHmm(context.state.suggestedDeparture))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                    }
                }

                // Today's Recycling Category Pill
                HStack(spacing: 6) {
                    Image(systemName: "arrow.3.trianglepath")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)
                    Text("今日回收：\(context.state.recycleHeadline)")
                        .font(.caption.weight(.bold))
                    Text("· \(context.state.recycleDetail)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(16)
            .activityBackgroundTint(Color(.systemBackground))
            .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(context.attributes.cityDisplayName, systemImage: "truck.box.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.yellow)
                        Text(context.attributes.stopName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(timerInterval: Date()...max(Date(), context.state.estimatedArrival), countsDown: true)
                            .font(.title3.weight(.bold).monospacedDigit())
                            .multilineTextAlignment(.trailing)
                        Text("建議 \(ScheduleCalculator.formatTimeHHmm(context.state.suggestedDeparture)) 出門")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.3.trianglepath")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.green)
                        Text(context.state.recycleHeadline)
                            .font(.caption.weight(.bold))
                        Text(context.state.recycleDetail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Image(systemName: "truck.box.fill")
                        .foregroundStyle(.yellow)
                    Circle()
                        .fill(context.state.isLiveGPS ? Color.green : Color.gray)
                        .frame(width: 5, height: 5)
                }
            } compactTrailing: {
                Text(timerInterval: Date()...max(Date(), context.state.estimatedArrival), countsDown: true)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .frame(maxWidth: 46)
            } minimal: {
                Image(systemName: "truck.box.fill")
                    .foregroundStyle(.yellow)
            }
        }
    }
}
