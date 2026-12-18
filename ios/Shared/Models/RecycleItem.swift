import Foundation

public enum RecycleBucket: String, Codable, CaseIterable, Sendable {
    case flat       // 平面類（台北週一、五）
    case threeD     // 立體類（台北週二、四、六）
    case other      // 其他類（電池、燈管、安全帽、雨傘等）
    case general    // 一般垃圾（不可回收）
    case foodWaste  // 廚餘

    public var badgeTitle: String {
        switch self {
        case .flat: return "平面類回收"
        case .threeD: return "立體類回收"
        case .other: return "其他類回收"
        case .general: return "一般垃圾"
        case .foodWaste: return "廚餘"
        }
    }

    public var taipeiScheduleHint: String {
        switch self {
        case .flat: return "臺北市：每週一、五收運"
        case .threeD: return "臺北市：每週二、四、六收運"
        case .other: return "臺北市：每週一、二、四、五、六皆收"
        case .general: return "裝入專用袋丟入一般垃圾車"
        case .foodWaste: return "瀝乾水分倒入垃圾車後方廚餘桶"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .flat: return "doc.on.doc.fill"
        case .threeD: return "shippingbox.fill"
        case .other: return "battery.100.bolt"
        case .general: return "trash.fill"
        case .foodWaste: return "leaf.fill"
        }
    }
}

public struct RecycleItem: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let keywords: [String]
    public let bucket: RecycleBucket
    public let categoryLabel: String
    public let tip: String

    public func matches(query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return true }
        if name.lowercased().contains(q) || categoryLabel.lowercased().contains(q) || tip.lowercased().contains(q) {
            return true
        }
        return keywords.contains { $0.lowercased().contains(q) }
    }
}
