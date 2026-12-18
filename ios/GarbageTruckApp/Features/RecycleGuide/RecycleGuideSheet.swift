import SwiftUI

/// Today's recycling category detail + 100% offline "這個可以丟嗎？" item classifier dictionary.
struct RecycleGuideSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""
    @State private var selectedBucket: RecycleBucket?

    private var filteredItems: [RecycleItem] {
        viewModel.recycleItems.filter { item in
            let matchesBucket = (selectedBucket == nil) || (item.bucket == selectedBucket)
            return matchesBucket && item.matches(query: query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // Section 1: Today's exact classification for the currently selected stop
                if let info = viewModel.selectedArrivalInfo, query.isEmpty, selectedBucket == nil {
                    let summary = info.isToday ? info.collectionSummary : (info.tomorrowPreview ?? info.collectionSummary)
                    Section(info.isToday ? "今日收運分類明細" : "下次收運分類預告") {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(summary.recycleTitle, systemImage: summary.tone.sfSymbol)
                                .font(.headline)
                                .foregroundStyle(summary.tone.primaryColor)

                            ForEach(summary.recycleExamples, id: \.self) { example in
                                HStack(alignment: .top, spacing: 8) {
                                    Text("•")
                                        .foregroundStyle(summary.tone.primaryColor)
                                    Text(example)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                // Section 2: Quick bucket filter pills
                Section("快速分類篩選（離線可用）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip(title: "全部", bucket: nil)
                            ForEach(RecycleBucket.allCases, id: \.self) { bucket in
                                filterChip(title: bucket.badgeTitle, bucket: bucket)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                }

                // Section 3: Matching offline items
                Section("這個可以丟嗎？（共 \(filteredItems.count) 項）") {
                    ForEach(filteredItems) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label(item.name, systemImage: item.bucket.sfSymbol)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(item.bucket.badgeTitle)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(item.bucket.tintColor)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(item.bucket.tintColor.opacity(0.16), in: Capsule())
                            }

                            Text(item.tip)
                                .font(.caption)
                                .foregroundStyle(TrashNowTheme.secondaryText)

                            if viewModel.selectedCity == .taipei {
                                Text(item.bucket.taipeiScheduleHint)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(item.bucket.tintColor)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .searchable(text: $query, prompt: "輸入物品（例：便當盒、安全帽、發票、電池）")
            .navigationTitle("回收分類與速查")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func filterChip(title: String, bucket: RecycleBucket?) -> some View {
        let isSelected = selectedBucket == bucket
        Button {
            selectedBucket = bucket
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? TrashNowTheme.accentSolidFill : TrashNowTheme.controlSurface, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.clear : TrashNowTheme.controlBorder, lineWidth: 1)
                )
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}
