import SwiftUI

/// Clean 3-second information hierarchy:
/// 1) Stop name + transparent data trust badge (Live GPS vs Schedule)
/// 2) Hero countdown + suggested departure time
/// 3) Today's exact recycling classification card (+ tap for offline item lookup)
/// 4) 1-tap quick-switcher for the 5 nearest upcoming stops
/// 5) Dynamic Island & Local Reminder buttons
/// 6) Expanded: full weekly schedule
struct StopSummarySheetContent: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let stop = viewModel.selectedStop, let info = viewModel.selectedArrivalInfo {
                    headerRow(stop: stop)
                    countdownHero(stop: stop, info: info)
                    recyclingHighlightCard(info: info)

                    if !viewModel.nearbyUpcomingStops.isEmpty {
                        nearbyFiveQuickSwitcher
                    }

                    quickActionRow(stop: stop)

                    Divider()
                        .padding(.vertical, 2)

                    weeklyScheduleSection(stop: stop)
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("正在自動尋找您附近最近 5 個未過站清運點…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - 1. Header & Trust Badge

    @ViewBuilder
    private func headerRow(stop: TrashStop) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(stop.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Text(stop.locationSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    trustPill(viewModel.selectedTrust)
                }
            }

            Spacer(minLength: 8)

            Button {
                viewModel.toggleFavorite(stop)
            } label: {
                let isFav = viewModel.favoriteStopIDs.contains(stop.id)
                Image(systemName: isFav ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(isFav ? .orange : .secondary)
                    .frame(width: 36, height: 36)
                    .background(Color(.secondarySystemBackground), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.favoriteStopIDs.contains(stop.id) ? "取消收藏此清運點" : "收藏並釘選此清運點")
        }
    }

    @ViewBuilder
    private func trustPill(_ trust: DataSourceTrust) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(trust.isLive ? Color.green : Color.secondary)
                .frame(width: 6, height: 6)
            Text(trust.isLive ? "即時 GPS" : "表定預估")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(trust.isLive ? .green : .secondary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background((trust.isLive ? Color.green : Color.secondary).opacity(0.12), in: Capsule())
    }

    // MARK: - 2. Countdown Hero

    @ViewBuilder
    private func countdownHero(stop: TrashStop, info: NextArrivalInfo) -> some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(info.isToday ? "下一班垃圾車" : (info.isPassedToday ? "今日已過站・下次收運" : "今日停收・下次收運"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(ScheduleCalculator.formatCountdown(from: viewModel.now, to: info.arrivalDate))
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text("表定 \(stop.arrivalTime)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Label("步行約 \(viewModel.walkingMinutes) 分", systemImage: "figure.walk")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                if info.isToday {
                    Text("建議 \(ScheduleCalculator.formatTimeHHmm(info.suggestedDepartureDate)) 出門")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
            }
        }
    }

    // MARK: - 3. Today's Recycling Classification Card

    @ViewBuilder
    private func recyclingHighlightCard(info: NextArrivalInfo) -> some View {
        let displaySummary = info.isToday ? info.collectionSummary : (info.tomorrowPreview ?? info.collectionSummary)
        let prefixLabel = info.isToday ? "今日回收分類" : "下次收運預告"

        Button {
            viewModel.isRecycleGuidePresented = true
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Image(systemName: displaySummary.tone.sfSymbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(displaySummary.tone.primaryColor)
                        .frame(width: 36, height: 36)
                        .background(displaySummary.tone.primaryColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(prefixLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(displaySummary.tone.primaryColor)

                        Text(displaySummary.recycleTitle)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.primary)
                    }

                    Spacer()

                    HStack(spacing: 3) {
                        Text("物品速查")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(displaySummary.tone.primaryColor)
                }

                Text(displaySummary.recycleSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let extra = displaySummary.extraNote {
                    Text(extra)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    statusChip(title: "一般垃圾", active: displaySummary.hasGeneralTrash, color: CollectionTone.generalOnly.primaryColor)
                    statusChip(title: "廚餘", active: displaySummary.hasFoodWaste, color: .brown)
                    statusChip(title: "資源回收", active: displaySummary.hasRecycling, color: displaySummary.tone.primaryColor)
                }
            }
            .padding(14)
            .background(displaySummary.tone.softBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(displaySummary.tone.primaryColor.opacity(0.25), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func statusChip(title: String, active: Bool, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: active ? "checkmark.circle.fill" : "minus.circle")
                .font(.caption2)
            Text(title)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(active ? color : .secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(.systemBackground).opacity(0.75), in: Capsule())
    }

    // MARK: - 4. 1-Tap Quick-Switcher for 5 Nearest Upcoming Stops

    @ViewBuilder
    private var nearbyFiveQuickSwitcher: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(viewModel.hasUpcomingToday ? "附近未過站・最近 5 點" : "附近最近 5 點（下次收運）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.nearbyUpcomingStops) { item in
                        let isSelected = viewModel.selectedStop?.id == item.stop.id
                        Button {
                            Task { await viewModel.selectStop(item.stop, centerMap: true) }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Text(item.stop.arrivalTime)
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                    Text(formatMeters(item.distanceMeters))
                                        .font(.caption2.weight(.medium))
                                        .opacity(0.8)
                                }
                                Text(item.stop.name)
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .frame(maxWidth: 112, alignment: .leading)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? Color.accentColor : Color(.secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 5. Quick Actions (Dynamic Island + Local Reminder)

    @ViewBuilder
    private func quickActionRow(stop: TrashStop) -> some View {
        let isTracking = viewModel.liveActivityManager.activeStopID == stop.id
        let isReminding = viewModel.enabledReminderStopIDs.contains(stop.id)

        HStack(spacing: 10) {
            Button {
                Task { await viewModel.toggleLiveActivity() }
            } label: {
                Label(
                    isTracking ? "結束動態島" : "動態島倒數",
                    systemImage: isTracking ? "stop.circle.fill" : "platter.filled.top.and.arrow.up.iphone"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(isTracking ? Color.red.opacity(0.14) : Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(isTracking ? .red : .white)
            }
            .buttonStyle(.plain)

            Button {
                Task { await viewModel.toggleReminder(for: stop) }
            } label: {
                Label(
                    isReminding ? "提前 \(viewModel.reminderLeadMinutes) 分提醒中" : "開啟到站提醒",
                    systemImage: isReminding ? "bell.badge.fill" : "bell"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(isReminding ? Color.green.opacity(0.15) : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(isReminding ? .green : .primary)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 6. Expanded Weekly Schedule

    @ViewBuilder
    private func weeklyScheduleSection(stop: TrashStop) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("一週清運與回收表")
                .font(.headline)

            let rows = ScheduleCalculator.weeklySchedule(for: stop, referenceDate: viewModel.now)
            VStack(spacing: 6) {
                ForEach(rows) { row in
                    HStack(spacing: 10) {
                        Text(row.weekdayLabel)
                            .font(.subheadline.weight(row.isToday ? .bold : .medium))
                            .foregroundStyle(row.isToday ? Color.accentColor : .primary)
                            .frame(width: 36, alignment: .leading)

                        Text(row.summary.recycleTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(row.summary.isCollectionDay ? row.summary.tone.primaryColor : .secondary)

                        Spacer()

                        if row.summary.isCollectionDay {
                            Text(stop.arrivalTime)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        } else {
                            Text("停收")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        row.isToday ? Color.accentColor.opacity(0.09) : Color(.secondarySystemBackground).opacity(0.6),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
            }
        }
    }

    private func formatMeters(_ meters: Double) -> String {
        if meters < 1000 {
            return "\(Int(meters))m"
        }
        return String(format: "%.1fkm", meters / 1000.0)
    }
}
