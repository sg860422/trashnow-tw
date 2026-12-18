import SwiftUI

/// Ultra-clean 3-second information hierarchy (v1.1):
/// 1) Stop name + stay duration + transparent Live GPS / Schedule pill
/// 2) Hero countdown + walking & suggested departure time
/// 3) Exception-only Today's Recycling Card (zero redundant checkmarks!)
/// 4) Quick-switcher: ⚡ Fastest Catchable within 5-min walk + Nearest 5 stops
/// 5) Action row: Apple Maps Walking Navigation + Dynamic Island + Local Reminder
/// (Weekly schedule cleanly moved to Settings!)
struct StopSummarySheetContent: View {
    @Bindable var viewModel: AppViewModel

    private let rescueOrange = Color(red: 0.96, green: 0.48, blue: 0.06)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let stop = viewModel.selectedStop, let info = viewModel.selectedArrivalInfo {
                    headerRow(stop: stop)
                    countdownHero(stop: stop, info: info)
                    recyclingHighlightCard(info: info)

                    if viewModel.fastestCatchableStop != nil || !viewModel.nearbyUpcomingStops.isEmpty {
                        nearbyQuickSwitcher
                    }

                    quickActionRow(stop: stop)
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("正在自動尋找您附近最近未過站清運點…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 28)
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

    // MARK: - 2. Countdown Hero + Stay Duration

    @ViewBuilder
    private func countdownHero(stop: TrashStop, info: NextArrivalInfo) -> some View {
        let isRescueParked = viewModel.fastestCatchableStop?.stop.id == stop.id
            && viewModel.fastestCatchableStop?.isCurrentlyParked == true

        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    isRescueParked
                        ? "垃圾車停靠中・趕快出門！"
                        : (info.isToday ? "下一班垃圾車" : (info.isPassedToday ? "今日已過站・下次收運" : "今日停收・下次收運"))
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(isRescueParked ? rescueOrange : .secondary)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if isRescueParked, let rem = viewModel.fastestCatchableStop?.remainingStayMinutes {
                        Text("剩 \(rem) 分離開")
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(rescueOrange)
                    } else {
                        Text(ScheduleCalculator.formatCountdown(from: viewModel.now, to: info.arrivalDate))
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }

                    Text("表定 \(stop.arrivalTime)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                // Clear stay duration indicator (especially useful to distinguish 5-min quick stops vs 20+ min fixed stops)
                if let stay = stop.stayDurationMinutes {
                    HStack(spacing: 5) {
                        Image(systemName: stop.isLongStay ? "hourglass.circle.fill" : "clock")
                            .font(.caption2.weight(.semibold))
                        if let lv = stop.leaveTime {
                            Text(stop.isLongStay ? "寬裕長停 \(stay) 分鐘（\(stop.arrivalTime)–\(lv)）" : "停留約 \(stay) 分鐘（\(stop.arrivalTime)–\(lv)）")
                                .font(.caption2.weight(.semibold))
                        } else {
                            Text("停留約 \(stay) 分鐘")
                                .font(.caption2.weight(.semibold))
                        }
                    }
                    .foregroundStyle(stop.isLongStay ? Color.accentColor : .secondary)
                    .padding(.horizontal, stop.isLongStay ? 8 : 0)
                    .padding(.vertical, stop.isLongStay ? 3 : 0)
                    .background(stop.isLongStay ? Color.accentColor.opacity(0.12) : .clear, in: Capsule())
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Label("步行約 \(viewModel.walkingMinutes) 分", systemImage: "figure.walk")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                if info.isToday && !isRescueParked {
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

    // MARK: - 3. Exception-Only Today's Recycling Card

    @ViewBuilder
    private func recyclingHighlightCard(info: NextArrivalInfo) -> some View {
        let displaySummary = info.isToday ? info.collectionSummary : (info.tomorrowPreview ?? info.collectionSummary)
        let prefixLabel = info.isToday ? "今日回收分類" : "下次收運預告"

        Button {
            viewModel.isRecycleGuidePresented = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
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

                // Exception-only warning: only show when this route genuinely has NO recycling truck today
                if displaySummary.isCollectionDay && !displaySummary.hasRecycling {
                    Label("今日無資源回收車，請勿提回收物下樓", systemImage: "exclamationmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CollectionTone.generalOnly.primaryColor)
                        .padding(.top, 2)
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

    // MARK: - 4. Quick-Switcher: ⚡ Fastest Catchable + Nearest 5 Stops

    @ViewBuilder
    private var nearbyQuickSwitcher: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(viewModel.hasUpcomingToday ? "附近未過站・一鍵切換" : "附近最近 5 點（下次收運）")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // Pinned #0: ⚡ Fastest Catchable Rescue Stop within 5-minute walk
                    if let rescue = viewModel.fastestCatchableStop {
                        let isSelected = viewModel.selectedStop?.id == rescue.stop.id
                        Button {
                            Task { await viewModel.selectStop(rescue.stop, centerMap: true) }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Image(systemName: "bolt.fill")
                                        .font(.caption2.weight(.bold))
                                    Text(rescue.isCurrentlyParked ? "停靠中" : "最快 \(rescue.stop.arrivalTime)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                    Text("走\(rescue.walkingMinutes)分")
                                        .font(.caption2.weight(.medium))
                                        .opacity(0.9)
                                }
                                Text(rescue.stop.name)
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .frame(maxWidth: 126, alignment: .leading)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? rescueOrange : rescueOrange.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(rescueOrange.opacity(isSelected ? 0 : 0.45), lineWidth: 1)
                            )
                            .foregroundStyle(isSelected ? .white : rescueOrange)
                        }
                        .buttonStyle(.plain)
                    }

                    // Remaining Nearest 5 Upcoming Stops (skip duplicate if already shown as ⚡ rescue)
                    ForEach(viewModel.nearbyUpcomingStops.filter { $0.stop.id != viewModel.fastestCatchableStop?.stop.id }) { item in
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

    // MARK: - 5. Quick Actions: Apple Maps Walking Navigation + Dynamic Island + Reminder

    @ViewBuilder
    private func quickActionRow(stop: TrashStop) -> some View {
        let isTracking = viewModel.liveActivityManager.activeStopID == stop.id
        let isReminding = viewModel.enabledReminderStopIDs.contains(stop.id)

        VStack(spacing: 8) {
            // Primary CTA: One-tap Apple Maps Walking Navigation!
            Button {
                viewModel.openAppleMapsWalkingNavigation(to: stop)
            } label: {
                Label("步行導航至此清運點（Apple 地圖）", systemImage: "figure.walk.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                Button {
                    Task { await viewModel.toggleLiveActivity() }
                } label: {
                    Label(
                        isTracking ? "結束動態島" : "動態島倒數",
                        systemImage: isTracking ? "stop.circle.fill" : "platter.filled.top.and.arrow.up.iphone"
                    )
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(isTracking ? Color.red.opacity(0.14) : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(isTracking ? .red : .primary)
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.toggleReminder(for: stop) }
                } label: {
                    Label(
                        isReminding ? "提前 \(viewModel.reminderLeadMinutes) 分提醒中" : "開啟到站提醒",
                        systemImage: isReminding ? "bell.badge.fill" : "bell"
                    )
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(isReminding ? Color.green.opacity(0.15) : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(isReminding ? .green : .primary)
                }
                .buttonStyle(.plain)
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
