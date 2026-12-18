import MapKit
import SwiftUI

struct MapHomeView: View {
    @Bindable var viewModel: AppViewModel
    @State private var selectedDetent: PresentationDetent = .fraction(0.46)

    var body: some View {
        ZStack(alignment: .top) {
            // 1. Full-screen native Apple MapKit (zero Google Maps SDK bloat)
            Map(position: $viewModel.cameraPosition) {
                ForEach(viewModel.stops) { stop in
                    let isSelected = viewModel.selectedStop?.id == stop.id
                    let isFavorite = viewModel.favoriteStopIDs.contains(stop.id)

                    Annotation(stop.name, coordinate: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude)) {
                        Button {
                            Task { await viewModel.selectStop(stop, centerMap: true) }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? Color.accentColor : (isFavorite ? Color.orange : Color(.systemBackground)))
                                    .frame(width: isSelected ? 36 : 28, height: isSelected ? 36 : 28)
                                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                                Image(systemName: isFavorite ? "star.fill" : "trash.fill")
                                    .font(.system(size: isSelected ? 15 : 12, weight: .semibold))
                                    .foregroundStyle(isSelected || isFavorite ? .white : .primary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(stop.name)，表定 \(stop.arrivalTime)")
                    }
                }

                // Live GPS trucks (rendered only when live feed is active)
                if let trucks = viewModel.liveSnapshot?.trucks {
                    ForEach(trucks) { truck in
                        Annotation(truck.car, coordinate: CLLocationCoordinate2D(latitude: truck.lat, longitude: truck.lng)) {
                            ZStack {
                                Circle()
                                    .fill(Color.yellow)
                                    .frame(width: 34, height: 34)
                                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                                    .shadow(radius: 3)
                                Image(systemName: "truck.box.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.black)
                            }
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass()
            }
            .ignoresSafeArea()

            // 2. Minimal Floating Top Controls + Conditional Holiday/Typhoon Banner
            VStack(spacing: 10) {
                HStack(spacing: 10) {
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
                        Image(systemName: "location.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 40, height: 40)
                            .background(.ultraThinMaterial, in: Circle())
                            .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("尋找離我最近的清運點")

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

                // Special Holiday / Typhoon Alert Banner (hidden on normal days to keep UI uncluttered)
                if let banner = viewModel.activeSpecialBanner {
                    SpecialAlertBannerView(banner: banner)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        // 3. Persistent Apple Maps–style 3-Detent Bottom Sheet
        .sheet(isPresented: .constant(true)) {
            StopSummarySheetContent(viewModel: viewModel)
                .presentationDetents([.height(170), .fraction(0.46), .large], selection: $selectedDetent)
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
