import SwiftUI

/// Ultra-clean 3-second information hierarchy (v1.1.1):
/// 1) Stop name + stay duration + transparent Live GPS / Schedule pill
/// 2) Hero countdown + integrated Walking Navigation CTA ("步行 X 分") + suggested departure time
/// 3) Exception-only Today's Recycling Card (WCAG AA/AAA adaptive contrast)
/// 4) Quick-switcher: ⚡ Fastest Catchable within 5-min walk + Nearest 5 stops
/// 5) Compact Action row: Dynamic Island + Local Reminder
struct StopSummarySheetContent: View {
    @Bindable var viewModel: AppViewModel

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
                            .foregroundStyle(TrashNowTheme.secondaryText)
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
                        .font(.caption.weight(.medium))
                        .foregroundStyle(TrashNowTheme.secondaryText)
                    Text("·")
                        .foregroundStyle(TrashNowTheme.subtleText)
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
                    .foregroundStyle(isFav ? TrashNowTheme.warningForeground : TrashNowTheme.secondaryText)
                    .frame(width: 36, height: 36)
                    .background(TrashNowTheme.controlSurface, in: Circle())
                    .overlay(Circle().stroke(TrashNowTheme.controlBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.favoriteStopIDs.contains(stop.id) ? "取消收藏此清運點" : "收藏並釘選此清運點")
        }
    }

    @ViewBuilder
    private func trustPill(_ trust: DataSourceTrust) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(trust.isLive ? TrashNowTheme.accentForeground : TrashNowTheme.secondaryText)
                .frame(width: 6, height: 6)
            Text(trust.isLive ? "即時 GPS" : "表定預估")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(trust.isLive ? TrashNowTheme.accentForeground : TrashNowTheme.secondaryText)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(trust.isLive ? TrashNowTheme.accentSoftFill : TrashNowTheme.neutralPillFill, in: Capsule())
    }

    // MARK: - 2. Countdown Hero + Contextual Walking Navigation (Plan B)

    private enum WalkingNavProminence {
        /// Routine / favorited or nearest home stop: calm, subtle pill that never competes with the countdown.
        case subtle
        /// Unfamiliar stop (from search or non-favorite alternative): prominent emerald navigation CTA.
        case highlighted
        /// ⚡ Fastest catchable rescue stop: urgent burnt-orange CTA to help chase the truck.
        case urgentRescue
    }

    private func walkingNavProminence(for stop: TrashStop, isRescue: Bool, isRescueParked: Bool) -> WalkingNavProminence {
        let isFavorite = viewModel.favoriteStopIDs.contains(stop.id)
        if isRescue && (!isFavorite || isRescueParked) {
            return .urgentRescue
        }
        if isFavorite {
            return .subtle
        }
        let isNearestRoutine = viewModel.nearbyUpcomingStops.first?.stop.id == stop.id
        if viewModel.lastSelectionFromSearch || (!isNearestRoutine && viewModel.walkingMinutes >= 3) {
            return .highlighted
        }
        return .subtle
    }

    @ViewBuilder
    private func countdownHero(stop: TrashStop, info: NextArrivalInfo) -> some View {
        let isRescue = viewModel.fastestCatchableStop?.stop.id == stop.id
        let isRescueParked = isRescue && (viewModel.fastestCatchableStop?.isCurrentlyParked == true)
        let navProminence = walkingNavProminence(for: stop, isRescue: isRescue, isRescueParked: isRescueParked)

        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    isRescueParked
                        ? "垃圾車停靠中・趕快出門！"
                        : (info.isToday ? "下一班垃圾車" : (info.isPassedToday ? "今日已過站・下次收運" : "今日停收・下次收運"))
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(isRescueParked ? TrashNowTheme.rescueForeground : TrashNowTheme.secondaryText)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if isRescueParked, let rem = viewModel.fastestCatchableStop?.remainingStayMinutes {
                        Text("剩 \(rem) 分離開")
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(TrashNowTheme.rescueForeground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    } else {
                        Text(ScheduleCalculator.formatCountdown(from: viewModel.now, to: info.arrivalDate))
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    Text("表定 \(stop.arrivalTime)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(TrashNowTheme.secondaryText)
                        .lineLimit(1)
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
                    .foregroundStyle(stop.isLongStay ? TrashNowTheme.accentForeground : TrashNowTheme.secondaryText)
                    .padding(.horizontal, stop.isLongStay ? 8 : 0)
                    .padding(.vertical, stop.isLongStay ? 3 : 0)
                    .background(stop.isLongStay ? TrashNowTheme.accentSoftFill : .clear, in: Capsule())
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 6) {
                walkingNavigationButton(for: stop, prominence: navProminence)

                if info.isToday && !isRescueParked {
                    Text("建議 \(ScheduleCalculator.formatTimeHHmm(info.suggestedDepartureDate)) 出門")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(TrashNowTheme.accentForeground)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(TrashNowTheme.accentSoftFill, in: Capsule())
                        .overlay(Capsule().stroke(TrashNowTheme.accentBorder, lineWidth: 0.75))
                        .fixedSize()
                }
            }
        }
    }

    @ViewBuilder
    private func walkingNavigationButton(for stop: TrashStop, prominence: WalkingNavProminence) -> some View {
        Button {
            viewModel.openAppleMapsWalkingNavigation(to: stop)
        } label: {
            switch prominence {
            case .subtle:
                HStack(spacing: 5) {
                    Image(systemName: "figure.walk.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(TrashNowTheme.accentForeground)
                    Text("步行 \(viewModel.walkingMinutes) 分")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(TrashNowTheme.secondaryText)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(TrashNowTheme.controlSurface, in: Capsule())
                .overlay(Capsule().stroke(TrashNowTheme.controlBorder, lineWidth: 1))

            case .highlighted, .urgentRescue:
                let fill = (prominence == .urgentRescue) ? TrashNowTheme.rescueSolidFill : TrashNowTheme.accentSolidFill
                let subtitle = (prominence == .urgentRescue) ? "追車導航" : "路線導航"
                HStack(spacing: 6) {
                    Image(systemName: "figure.walk.circle.fill")
                        .font(.system(size: 25, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("步行 \(viewModel.walkingMinutes) 分")
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                        HStack(spacing: 2) {
                            Text(subtitle)
                                .font(.caption2.weight(.semibold))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .opacity(0.92)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: fill.opacity(0.28), radius: 5, y: 2)
            }
        }
        .buttonStyle(.plain)
        .fixedSize()
        .animation(.easeInOut(duration: 0.2), value: prominence)
        .accessibilityLabel("步行約 \(viewModel.walkingMinutes) 分鐘，點擊開啟 Apple 地圖步行導航")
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
                        .background(displaySummary.tone.primaryColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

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
                    .foregroundStyle(TrashNowTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                if let extra = displaySummary.extraNote {
                    Text(extra)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(TrashNowTheme.secondaryText)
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
                    .stroke(displaySummary.tone.borderColor, lineWidth: 1)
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
                .foregroundStyle(TrashNowTheme.secondaryText)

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
                                        .font(.caption2.weight(.semibold))
                                }
                                Text(rescue.stop.name)
                                    .font(.caption2.weight(.medium))
                                    .lineLimit(1)
                                    .frame(maxWidth: 126, alignment: .leading)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? TrashNowTheme.rescueSolidFill : TrashNowTheme.rescueSoftFill,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isSelected ? Color.clear : TrashNowTheme.rescueBorder, lineWidth: 1)
                            )
                            .foregroundStyle(isSelected ? Color.white : TrashNowTheme.rescueForeground)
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
                                        .foregroundStyle(isSelected ? .white : .primary)
                                    Text(formatMeters(item.distanceMeters))
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(isSelected ? Color.white.opacity(0.92) : TrashNowTheme.secondaryText)
                                }
                                Text(item.stop.name)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(isSelected ? Color.white : TrashNowTheme.secondaryText)
                                    .lineLimit(1)
                                    .frame(maxWidth: 112, alignment: .leading)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? TrashNowTheme.accentSolidFill : TrashNowTheme.controlSurface,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isSelected ? Color.clear : TrashNowTheme.controlBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 5. Quick Actions: Dynamic Island + Local Reminder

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
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 8)
                .background(
                    isTracking ? TrashNowTheme.destructiveSoftFill : TrashNowTheme.controlSurface,
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(isTracking ? TrashNowTheme.destructiveBorder : TrashNowTheme.controlBorder, lineWidth: 1)
                )
                .foregroundStyle(isTracking ? TrashNowTheme.destructiveForeground : .primary)
            }
            .buttonStyle(.plain)

            Button {
                Task { await viewModel.toggleReminder(for: stop) }
            } label: {
                Label(
                    isReminding ? "提前 \(viewModel.reminderLeadMinutes) 分鐘提醒" : "開啟到站提醒",
                    systemImage: isReminding ? "bell.badge.fill" : "bell"
                )
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 8)
                .background(
                    isReminding ? TrashNowTheme.accentSoftFill : TrashNowTheme.controlSurface,
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(isReminding ? TrashNowTheme.accentBorder : TrashNowTheme.controlBorder, lineWidth: 1)
                )
                .foregroundStyle(isReminding ? TrashNowTheme.accentForeground : .primary)
            }
            .buttonStyle(.plain)
        }
    }

    private func formatMeters(_ meters: Double) -> String {
        if meters < 1000 {
            return "\(Int(meters))m"
        }
        return String(format: "%.1fkm", meters / 1000.0)
    }
}
