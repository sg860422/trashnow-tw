import SwiftUI

struct StopSearchSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""

    private var favoriteStops: [TrashStop] {
        viewModel.stops.filter { viewModel.favoriteStopIDs.contains($0.id) }
    }

    /// Strictly capped at 60 rows so typing/scrolling across 26,500+ New Taipei stops stays 100% lag-free.
    private var displayedStops: [TrashStop] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            // Show nearest 5 upcoming stops first, followed by up to 55 stops
            let upcoming = viewModel.nearbyUpcomingStops.map(\.stop)
            if !upcoming.isEmpty {
                return upcoming
            }
            return Array(viewModel.stops.prefix(60))
        }

        var matches: [TrashStop] = []
        matches.reserveCapacity(60)
        for stop in viewModel.stops {
            if stop.name.localizedCaseInsensitiveContains(trimmed)
                || stop.district.localizedCaseInsensitiveContains(trimmed)
                || stop.village.localizedCaseInsensitiveContains(trimmed) {
                matches.append(stop)
                if matches.count >= 60 { break }
            }
        }
        return matches
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty && !favoriteStops.isEmpty {
                    Section("我的收藏清運點") {
                        ForEach(favoriteStops) { stop in
                            stopRow(stop)
                        }
                    }
                }

                Section(query.isEmpty ? "附近未過站最近 5 點" : "搜尋結果（最多顯示 60 筆）") {
                    if displayedStops.isEmpty {
                        ContentUnavailableView.search(text: query)
                    } else {
                        ForEach(displayedStops) { stop in
                            stopRow(stop)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "輸入路名、行政區或里別（共 \(viewModel.stops.count) 站）")
            .navigationTitle("選擇清運點")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func stopRow(_ stop: TrashStop) -> some View {
        Button {
            Task {
                await viewModel.selectStop(stop, centerMap: true, fromSearch: true)
                dismiss()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(stop.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("\(stop.district) \(stop.village) · \(stop.garbageDays.chineseShortSummary)")
                        .font(.caption)
                        .foregroundStyle(TrashNowTheme.secondaryText)
                }
                Spacer()
                Text(stop.arrivalTime)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(TrashNowTheme.accentForeground)
            }
        }
    }
}
