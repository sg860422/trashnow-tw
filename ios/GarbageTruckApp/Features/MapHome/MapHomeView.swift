import MapKit
import SwiftUI

struct MapHomeView: View {
    @Bindable var viewModel: AppViewModel
    @State private var selectedDetent: PresentationDetent = .fraction(0.48)

    var body: some View {
        ZStack(alignment: .top) {
            // 1. Full-screen native Apple MapKit — strictly renders at most 5 nearest upcoming stops!
            Map(position: $viewModel.cameraPosition) {
                UserAnnotation()

                ForEach(Array(viewModel.visibleMapStops.enumerated()), id: \.element.id) { index, stop in
                    let isSelected = viewModel.selectedStop?.id == stop.id
                    let isFavorite = viewModel.favoriteStopIDs.contains(stop.id)

                    Annotation("", coordinate: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude)) {
                        Button {
                            Task { await viewModel.selectStop(stop, centerMap: true) }
                        } label: {
                            VStack(spacing: 2) {
                                HStack(spacing: 4) {
                                    Image(systemName: isFavorite ? "star.fill" : "truck.box.fill")
                                        .font(.system(size: isSelected ? 11 : 10, weight: .bold))
                                    Text(stop.arrivalTime)
                                        .font(.system(size: isSelected ? 13 : 11, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, isSelected ? 10 : 8)
                                .padding(.vertical, isSelected ? 6 : 4)
                                .background(
                                    isSelected
                                        ? Color.accentColor
                                        : (isFavorite ? Color.orange : Color(.systemBackground)),
                                    in: Capsule()
                                )
                                .foregroundStyle(isSelected || isFavorite ? .white : .primary)
                                .overlay(
                                    Capsule()
                                        .stroke(isSelected ? Color.white : Color.accentColor.opacity(0.35), lineWidth: isSelected ? 2 : 1)
                                )
                                .shadow(color: .black.opacity(isSelected ? 0.28 : 0.16), radius: isSelected ? 6 : 3, y: 2)

                                // Tiny pointer dot anchored to exact coordinate
                                Circle()
                                    .fill(isSelected ? Color.accentColor : Color(.systemBackground))
                                    .frame(width: 7, height: 7)
                                    .overlay(Circle().stroke(Color.accentColor, lineWidth: 1.5))
                            }
                            .scaleEffect(isSelected ? 1.08 : 1.0)
                            .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("第 \(index + 1) 近清運點 \(stop.name)，表定 \(stop.arrivalTime)")
                    }
                }

                // Live GPS trucks within 3 km (rendered only when live feed is active)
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

            // 2. Minimal Floating Top Controls + Status Pill + Conditional Holiday/Typhoon Banner
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    // Quick City Picker Pill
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
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    }
                    .foregroundStyle(.primary)

                    // Search Address / Stop Capsule
                    Button {
                        viewModel.isSearchPresented = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.secondary)
                            Text("搜尋清運點或地址")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)

                    // Single-shot Locate Button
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
                        .background(.ultraThinMaterial, in: Circle())
                        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("重新定位附近 5 個未過站清運點")

                    // Settings Button
                    Button {
                        viewModel.isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 40, height: 40)
                            .background(.ultraThinMaterial, in: Circle())
                            .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("設定")
                }

                // Subtle non-blocking status pill showing 5-stop filter state
                if viewModel.isLocatingUser || viewModel.isLoadingCity {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                        Text(viewModel.isLocatingUser ? "正在自動定位附近未過站清運點…" : "載入\(viewModel.selectedCity.displayName)清運點…")
                            .font(.caption.weight(.medium))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
                } else if !viewModel.hasUpcomingToday && !viewModel.nearbyUpcomingStops.isEmpty {
                    Text("今日已無未過站班次・顯示下次最近 5 站")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                }

                // Special Holiday / Typhoon Alert Banner
                if let banner = viewModel.activeSpecialBanner {
                    SpecialAlertBannerView(banner: banner)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
        }
        // 3. Persistent Apple Maps–style 3-Detent Bottom Sheet
        .sheet(isPresented: .constant(true)) {
            StopSummarySheetContent(viewModel: viewModel)
                .presentationDetents([.height(176), .fraction(0.48), .large], selection: $selectedDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.48)))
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
}

private struct SpecialAlertBannerView: View {
    let banner: SpecialDayBanner

    private var tint: Color {
        switch banner.severity {
        case .suspended: return Color(red: 0.84, green: 0.22, blue: 0.22)
        case .warning: return Color.orange
        case .info: return Color.blue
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
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)

            if let url = banner.sourceUrl {
                Link("公告", destination: url)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(tint.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
}
