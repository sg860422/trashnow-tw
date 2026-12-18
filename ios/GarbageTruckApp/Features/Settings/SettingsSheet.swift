import SwiftUI

struct SettingsSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss

    private let leadOptions = [5, 10, 15, 20, 30, 45, 60]
    private let bufferOptions = [0, 2, 3, 5, 8, 10]

    var body: some View {
        NavigationStack {
            Form {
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
                            .foregroundStyle(.secondary)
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
                    Text("所有提醒皆使用 iOS 本機系統排程，斷網或低耗電模式仍可準時通知且零背景耗電。")
                }

                Section("系統權限健康檢查") {
                    HStack {
                        Label("通知權限", systemImage: "bell.badge")
                        Spacer()
                        Text(notificationStatusLabel)
                            .font(.subheadline)
                            .foregroundStyle(viewModel.notificationManager.authorizationStatus == .authorized ? .green : .orange)
                    }

                    HStack {
                        Label("定位模式", systemImage: "battery.100percent")
                        Spacer()
                        Text("僅開啟時單次定位（省電）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("官方資料來源與公告") {
                    Link(destination: viewModel.selectedCity.officialEPAURL) {
                        Label("前往\(viewModel.selectedCity.displayName)環保局官網", systemImage: "safari")
                    }
                    Link(destination: URL(string: "https://www.dgpa.gov.tw/")!) {
                        Label("行政院人事總處停班停課查詢", systemImage: "cloud.bolt.rain")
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
