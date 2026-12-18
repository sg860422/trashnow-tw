import SwiftUI
import WidgetKit

struct TrashWidgetEntry: TimelineEntry {
    let date: Date
    let stopName: String
    let cityShortName: String
    let arrivalTimeLabel: String
    let arrivalDate: Date
    let suggestedDepartureLabel: String
    let isToday: Bool
    let summary: DayCollectionSummary
    let specialBanner: SpecialDayBanner?

    static var placeholder: TrashWidgetEntry {
        let sampleStop = TrashStop(
            id: "preview", city: .taipei, district: "大安區", village: "建安里",
            name: "忠孝東路四段 216 巷口", latitude: 25.0414, longitude: 121.5519,
            lineId: "L1", arrivalTime: "19:30"
        )
        let now = Date()
        let info = ScheduleCalculator.nextArrival(for: sampleStop, now: now)
        return TrashWidgetEntry(
            date: now,
            stopName: sampleStop.name,
            cityShortName: sampleStop.city.shortName,
            arrivalTimeLabel: sampleStop.arrivalTime,
            arrivalDate: info.arrivalDate,
            suggestedDepartureLabel: ScheduleCalculator.formatTimeHHmm(info.suggestedDepartureDate),
            isToday: info.isToday,
            summary: info.isToday ? info.collectionSummary : (info.tomorrowPreview ?? info.collectionSummary),
            specialBanner: nil
        )
    }
}

struct TrashWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TrashWidgetEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (TrashWidgetEntry) -> Void) {
        completion(buildEntry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TrashWidgetEntry>) -> Void) {
        let now = Date()
        let currentEntry = buildEntry(for: now)

        // Refresh conservatively: after arrival + 15m or next midnight (zero unnecessary battery wakes)
        let calendar = Calendar.taipei
        let nextMidnight = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(3600 * 6))
        let afterArrival = currentEntry.arrivalDate.addingTimeInterval(15 * 60)
        let nextRefresh = min(nextMidnight, max(now.addingTimeInterval(30 * 60), afterArrival))

        let timeline = Timeline(entries: [currentEntry], policy: .after(nextRefresh))
        completion(timeline)
    }

    private func buildEntry(for date: Date) -> TrashWidgetEntry {
        guard let snapshot = AppGroupStore.shared.loadPinnedSnapshot() else {
            return .placeholder
        }
        let holidays = AppGroupStore.shared.loadCachedHolidays()
        let resolver = SpecialScheduleResolver(holidays: holidays)
        let banner = snapshot.activeAlert ?? resolver.banner(for: snapshot.stop.city, on: date)
        let info = ScheduleCalculator.nextArrival(
            for: snapshot.stop,
            now: date,
            walkingMinutes: snapshot.walkingMinutes,
            bufferMinutes: snapshot.bufferMinutes,
            resolver: resolver
        )
        let displaySummary = info.isToday ? info.collectionSummary : (info.tomorrowPreview ?? info.collectionSummary)

        return TrashWidgetEntry(
            date: date,
            stopName: snapshot.stop.name,
            cityShortName: snapshot.stop.city.shortName,
            arrivalTimeLabel: snapshot.stop.arrivalTime,
            arrivalDate: info.arrivalDate,
            suggestedDepartureLabel: ScheduleCalculator.formatTimeHHmm(info.suggestedDepartureDate),
            isToday: info.isToday,
            summary: displaySummary,
            specialBanner: banner
        )
    }
}

struct TrashNowHomeWidget: Widget {
    let kind: String = "TrashNowHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TrashWidgetProvider()) { entry in
            TrashWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("倒垃圾與今日回收")
        .description("免開 App 一眼掌握下一班垃圾車時間與今日資源回收分類。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct TrashWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TrashWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            smallView
        case .systemMedium:
            mediumView
        case .accessoryRectangular:
            lockScreenView
        default:
            smallView
        }
    }

    private var showLiveTimer: Bool {
        let delta = entry.arrivalDate.timeIntervalSince(entry.date)
        return entry.isToday && delta > 0 && delta <= 2 * 3600
    }

    // MARK: - Small Home Screen Widget

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "truck.box.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(entry.summary.tone.widgetColor)
                Text(entry.stopName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WidgetTheme.secondaryText)
                    .lineLimit(1)
            }

            if let banner = entry.specialBanner, banner.severity == .suspended {
                Text(banner.shortTag)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(CollectionTone.alertSuspended.widgetColor)
            } else if showLiveTimer {
                Text(entry.arrivalDate, style: .timer)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            } else {
                Text(entry.arrivalTimeLabel)
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }

            Text(entry.isToday ? "建議 \(entry.suggestedDepartureLabel) 出門" : "下次收運預告")
                .font(.caption2.weight(.medium))
                .foregroundStyle(WidgetTheme.secondaryText)

            Spacer(minLength: 0)

            // Prominent today's recycling badge
            HStack(spacing: 4) {
                Image(systemName: entry.summary.tone.widgetSymbol)
                    .font(.caption2.weight(.bold))
                Text(entry.summary.recycleTitle)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(entry.summary.tone.widgetColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(entry.summary.tone.widgetSoftBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    // MARK: - Medium Home Screen Widget

    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(entry.cityShortName)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                    Text(entry.stopName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WidgetTheme.secondaryText)
                        .lineLimit(1)
                }

                if showLiveTimer {
                    Text(entry.arrivalDate, style: .timer)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                } else {
                    Text(entry.arrivalTimeLabel)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                }

                Text(entry.isToday ? "建議 \(entry.suggestedDepartureLabel) 出門" : "今日停收・下次收運")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(WidgetTheme.secondaryText)

                Spacer(minLength: 0)

                if let banner = entry.specialBanner {
                    Label(banner.shortTag, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(WidgetTheme.warningForeground)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(entry.isToday ? "今日回收分類" : "下次回收預告")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WidgetTheme.secondaryText)

                Label(entry.summary.recycleTitle, systemImage: entry.summary.tone.widgetSymbol)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(entry.summary.tone.widgetColor)
                    .lineLimit(1)

                Text(entry.summary.recycleSubtitle)
                    .font(.caption2)
                    .foregroundStyle(WidgetTheme.secondaryText)
                    .lineLimit(3)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    if entry.summary.hasGeneralTrash {
                        Text("一般垃圾")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WidgetTheme.warningForeground)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(WidgetTheme.warningForeground.opacity(0.16), in: Capsule())
                    }
                    if entry.summary.hasFoodWaste {
                        Text("廚餘")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WidgetTheme.foodWasteForeground)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(WidgetTheme.foodWasteForeground.opacity(0.16), in: Capsule())
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Lock Screen Rectangular Widget

    private var lockScreenView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "truck.box.fill")
                    .font(.caption2)
                Text(entry.arrivalTimeLabel)
                    .font(.caption.weight(.bold).monospacedDigit())
                if showLiveTimer {
                    Text("·")
                    Text(entry.arrivalDate, style: .timer)
                        .font(.caption.monospacedDigit())
                }
            }
            Text(entry.summary.recycleTitle)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(entry.stopName)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
