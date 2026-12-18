import SwiftUI

struct SettingsSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss

    private let leadOptions = [5, 10, 15, 20, 30, 45, 60]
    private let bufferOptions = [0, 2, 3, 5, 8, 10]

    var body: some View {
        NavigationStack {
            Form {
                // Moved here from Home Bottom Sheet so Home stays ultra-minimal!
                if let stop = viewModel.selectedStop {
                    Section {
                        NavigationLink {
                            WeeklyScheduleDetailView(stop: stop, now: viewModel.now)
                        } label: {
                            HStack {
                                Label("一週清運與回收表", systemImage: "calendar")
                                Spacer()
                                Text(stop.name)
                                    .font(.caption)
                                    .foregroundStyle(TrashNowTheme.secondaryText)
                                    .lineLimit(1)
                            }
                        }
                    } header: {
                        Text("班表查詢")
                    }
                }

                Section("服務縣市（MVP 六都）") {
                    Picker("目前縣市", selection: Binding(
                        get: { viewModel.selectedCity },
                        set: { newCity in Task { await viewModel.loadCity(newCity) } }
                    )) {
                        ForEach(CityCode.allCases) { city in
                            Text(city.displayName).tag(city)
                        }
                    }

                    HStack {
                        Text("即時車機 GPS 支援")
                        Spacer()
                        Text(viewModel.selectedCity.supportsLiveGPS ? "支援（依環保局訊號）" : "表定時刻模式")
                            .font(.subheadline)
                            .foregroundStyle(TrashNowTheme.secondaryText)
                    }
                }

                Section {
                    Picker("提前通知時間", selection: Binding(
                        get: { viewModel.reminderLeadMinutes },
                        set: { val in Task { await viewModel.updateReminderLeadMinutes(val) } }
                    )) {
                        ForEach(leadOptions, id: \.self) { mins in
                            Text("提前 \(mins) 分鐘").tag(mins)
                        }
                    }

                    Picker("出門保守緩衝", selection: Binding(
                        get: { viewModel.bufferMinutes },
                        set: { val in viewModel.updateBufferMinutes(val) }
                    )) {
                        ForEach(bufferOptions, id: \.self) { mins in
                            Text(mins == 0 ? "不額外緩衝" : "多預留 \(mins) 分鐘").tag(mins)
                        }
                    }
                } header: {
                    Text("提醒與出門時間")
                } footer: {
                    Text("提醒皆使用 iOS 本機系統排程，斷網或低耗電模式仍可準時通知。遇到春節或連假清運異動時，首頁會自動提前一週顯示提醒。")
                }

                Section("通知狀態") {
                    HStack {
                        Label("通知權限", systemImage: "bell.badge")
                        Spacer()
                        Text(notificationStatusLabel)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(viewModel.notificationManager.authorizationStatus == .authorized ? TrashNowTheme.accentForeground : TrashNowTheme.warningForeground)
                    }
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                await viewModel.notificationManager.refreshStatus()
            }
        }
    }

    private var notificationStatusLabel: String {
        switch viewModel.notificationManager.authorizationStatus {
        case .authorized, .provisional: return "正常運作"
        case .denied: return "已關閉（請至系統設定開啟）"
        case .notDetermined: return "尚未授權"
        default: return "未知"
        }
    }
}

private struct WeeklyScheduleDetailView: View {
    let stop: TrashStop
    let now: Date

    var body: some View {
        let rows = ScheduleCalculator.weeklySchedule(for: stop, referenceDate: now)
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(stop.name)
                        .font(.headline)
                    HStack(spacing: 6) {
                        Text(stop.locationSubtitle)
                        if let stay = stop.stayDurationMinutes {
                            Text("· 停留約 \(stay) 分鐘")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(TrashNowTheme.secondaryText)
                }
                .padding(.vertical, 2)
            }

            Section("週一至週日清運與回收") {
                ForEach(rows) { row in
                    HStack(spacing: 12) {
                        Text(row.weekdayLabel)
                            .font(.subheadline.weight(row.isToday ? .bold : .medium))
                            .foregroundStyle(row.isToday ? TrashNowTheme.accentForeground : .primary)
                            .frame(width: 36, alignment: .leading)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.summary.recycleTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(row.summary.isCollectionDay ? row.summary.tone.primaryColor : TrashNowTheme.secondaryText)
                            if row.summary.isCollectionDay {
                                Text(row.summary.recycleSubtitle)
                                    .font(.caption2)
                                    .foregroundStyle(TrashNowTheme.secondaryText)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()

                        if row.summary.isCollectionDay {
                            Text(stop.arrivalTime)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(TrashNowTheme.secondaryText)
                        } else {
                            Text("停收")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(TrashNowTheme.subtleText)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("一週清運與回收表")
        .navigationBarTitleDisplayMode(.inline)
    }
}
