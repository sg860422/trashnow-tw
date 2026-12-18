import MapKit
import SwiftUI

struct MapHomeView: View {
    @Bindable var viewModel: AppViewModel
    @State private var selectedDetent: PresentationDetent = .fraction(0.46)

    var body: some View {
        ZStack(alignment: .top) {
            // 1. Full-screen native Apple MapKit — strictly renders nearest 5 upcoming stops + ⚡ fastest catchable rescue stop!
            Map(position: $viewModel.cameraPosition) {
                UserAnnotation()

                ForEach(Array(viewModel.visibleMapStops.enumerated()), id: \.element.id) { index, stop in
                    let isSelected = viewModel.selectedStop?.id == stop.id
                    let isFavorite = viewModel.favoriteStopIDs.contains(stop.id)
                    let isRescue = viewModel.fastestCatchableStop?.stop.id == stop.id
                    let isRescueParked = isRescue && (viewModel.fastestCatchableStop?.isCurrentlyParked == true)

                    Annotation("", coordinate: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude)) {
                        Button {
                            Task { await viewModel.selectStop(stop, centerMap: true) }
                        } label: {
                            mapPinLabel(
                                stop: stop,
                                isSelected: isSelected,
                                isFavorite: isFavorite,
                                isRescue: isRescue,
                                isRescueParked: isRescueParked
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessibilityText(for: stop, index: index, isRescue: isRescue))
                    }
                }

                // Live GPS trucks within 3 km
                ForEach(viewModel.visibleLiveTrucks) { truck in
                    Annotation(truck.car, coordinate: CLLocationCoordinate2D(latitude: truck.lat, longitude: truck.lng)) {
                        ZStack {
                            Circle()
                                .fill(Color.yellow)
                                .frame(width: 32, height: 32)
                                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                                .shadow(radius: 3)
                            Image(systemName: "truck.box.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.black)
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass()
            }
            .ignoresSafeArea()

            // 2. Minimal Floating Top Controls + Status Pill + Conditional 7-Day Holiday/Typhoon Banner
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(CityCode.allCases) { city in
                            Button {
                                Task { await viewModel.loadCity(city) }
                            } label: {
                                Label(city.displayName, systemImage: city == viewModel.selectedCity ? "checkmark" : "")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(viewModel.selectedCity.shortName)
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().stroke(TrashNowTheme.controlBorder, lineWidth: 1))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .foregroundStyle(.primary)

                    Button {
                        viewModel.isSearchPresented = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(TrashNowTheme.secondaryText)
                            Text("搜尋清運點或地址")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(TrashNowTheme.secondaryText)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().stroke(TrashNowTheme.controlBorder, lineWidth: 1))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await viewModel.locateUserAndSelectNearest() }
                    } label: {
                        Group {
                            if viewModel.isLocatingUser {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "location.fill")
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                        .frame(width: 40, height: 40)
                        .background(.regularMaterial, in: Circle())
                        .overlay(Circle().stroke(TrashNowTheme.controlBorder, lineWidth: 1))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("重新定位附近清運點")

                    Button {
                        viewModel.isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 40, height: 40)
                            .background(.regularMaterial, in: Circle())
                            .overlay(Circle().stroke(TrashNowTheme.controlBorder, lineWidth: 1))
                            .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("設定與一週班表")
                }

                if viewModel.isLocatingUser || viewModel.isLoadingCity {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                        Text(viewModel.isLocatingUser ? "正在自動定位附近未過站清運點…" : "載入\(viewModel.selectedCity.displayName)清運點…")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(TrashNowTheme.controlBorder, lineWidth: 1))
                    .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                } else if !viewModel.hasUpcomingToday && !viewModel.nearbyUpcomingStops.isEmpty {
                    Text("今日已無未過站班次・顯示下次最近 5 站")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(TrashNowTheme.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().stroke(TrashNowTheme.controlBorder, lineWidth: 1))
                }

                // Special 7-Day Advance Holiday / Typhoon Alert Banner (hidden when no active notice)
                if let banner = viewModel.activeSpecialBanner {
                    SpecialAlertBannerView(banner: banner)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
        }
        // 3. Persistent Apple Maps–style Bottom Sheet (leaner without weekly table!)
        .sheet(isPresented: .constant(true)) {
            StopSummarySheetContent(viewModel: viewModel)
                .presentationDetents([.height(176), .fraction(0.46), .fraction(0.72)], selection: $selectedDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.46)))
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(26)
                .interactiveDismissDisabled()
                .sheet(isPresented: $viewModel.isRecycleGuidePresented) {
                    RecycleGuideSheet(viewModel: viewModel)
                }
                .sheet(isPresented: $viewModel.isSearchPresented) {
                    StopSearchSheet(viewModel: viewModel)
                }
                .sheet(isPresented: $viewModel.isSettingsPresented) {
                    SettingsSheet(viewModel: viewModel)
                }
        }
    }

    @ViewBuilder
    private func mapPinLabel(
        stop: TrashStop,
        isSelected: Bool,
        isFavorite: Bool,
        isRescue: Bool,
        isRescueParked: Bool
    ) -> some View {
        let bgColor: Color = {
            if isRescue { return TrashNowTheme.rescueSolidFill }
            if isSelected { return TrashNowTheme.accentSolidFill }
            if isFavorite { return TrashNowTheme.favoriteSolidFill }
            return Color(.secondarySystemBackground)
        }()
        let fgColor: Color = (isRescue || isSelected || isFavorite) ? .white : .primary
        let iconName: String = {
            if isRescue { return "bolt.fill" }
            if isFavorite { return "star.fill" }
            return "truck.box.fill"
        }()

        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: iconName)
                    .font(.system(size: (isSelected || isRescue) ? 11 : 10, weight: .bold))

                Text(isRescueParked ? "停靠中" : stop.arrivalTime)
                    .font(.system(size: (isSelected || isRescue) ? 13 : 11, weight: .bold, design: .rounded))
                    .monospacedDigit()

                // Show stay duration directly on map pin for generous >= 15 min long-stay stops
                if stop.isLongStay, let stay = stop.stayDurationMinutes {
                    Text("停\(stay)分")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            (isRescue || isSelected || isFavorite)
                                ? Color.white.opacity(0.24)
                                : TrashNowTheme.accentSoftFill,
                            in: Capsule()
                        )
                        .foregroundStyle(
                            (isRescue || isSelected || isFavorite)
                                ? Color.white
                                : TrashNowTheme.accentForeground
                        )
                }
            }
            .padding(.horizontal, (isSelected || isRescue) ? 10 : 8)
            .padding(.vertical, (isSelected || isRescue) ? 6 : 4)
            .background(bgColor, in: Capsule())
            .foregroundStyle(fgColor)
            .overlay(
                Capsule()
                    .stroke(
                        isSelected ? Color.white : (isRescue ? Color.white.opacity(0.92) : TrashNowTheme.accentBorder),
                        lineWidth: (isSelected || isRescue) ? 2 : 1.2
                    )
            )
            .shadow(
                color: isRescue ? TrashNowTheme.rescueSolidFill.opacity(0.45) : .black.opacity(isSelected ? 0.30 : 0.20),
                radius: (isSelected || isRescue) ? 7 : 3,
                y: 2
            )

            Circle()
                .fill(bgColor)
                .frame(width: 7, height: 7)
                .overlay(Circle().stroke(isRescue ? TrashNowTheme.rescueForeground : TrashNowTheme.accentForeground, lineWidth: 1.5))
        }
        .scaleEffect(isSelected ? 1.1 : (isRescue ? 1.05 : 1.0))
        .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
    }

    private func accessibilityText(for stop: TrashStop, index: Int, isRescue: Bool) -> String {
        let prefix = isRescue ? "步行 5 分鐘內最快趕得上的清運點" : "第 \(index + 1) 近清運點"
        let stay = stop.stayDurationMinutes.map { "，停留 \($0) 分鐘" } ?? ""
        return "\(prefix) \(stop.name)，表定 \(stop.arrivalTime)\(stay)"
    }
}

private struct SpecialAlertBannerView: View {
    let banner: SpecialDayBanner

    private var tint: Color {
        switch banner.severity {
        case .suspended: return TrashNowTheme.destructiveForeground
        case .warning: return TrashNowTheme.warningForeground
        case .info: return TrashNowTheme.infoForeground
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: banner.severity == .suspended ? "exclamationmark.triangle.fill" : "calendar.badge.exclamationmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(banner.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                Text(banner.message)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(TrashNowTheme.secondaryText)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(tint.opacity(0.45), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }
}
