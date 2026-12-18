import SwiftUI

struct StopSearchSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""

    private var favoriteStops: [TrashStop] {
        viewModel.stops.filter { viewModel.favoriteStopIDs.contains($0.id) }
    }

    private var filteredStops: [TrashStop] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return viewModel.stops }
        return viewModel.stops.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.district.localizedCaseInsensitiveContains(trimmed)
                || $0.village.localizedCaseInsensitiveContains(trimmed)
        }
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

                Section("\(viewModel.selectedCity.displayName)清運點（\(filteredStops.count)）") {
                    ForEach(filteredStops) { stop in
                        stopRow(stop)
                    }
                }
            }
            .searchable(text: $query, prompt: "輸入路名、行政區或里別")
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
                await viewModel.selectStop(stop, centerMap: true)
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
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(stop.arrivalTime)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.accentColor)
            }
        }
    }
}
