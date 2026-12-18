import Foundation

public enum CityCode: String, CaseIterable, Codable, Identifiable, Sendable {
    case taipei
    case newtaipei
    case taoyuan
    case taichung
    case tainan
    case kaohsiung

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .taipei: return "臺北市"
        case .newtaipei: return "新北市"
        case .taoyuan: return "桃園市"
        case .taichung: return "臺中市"
        case .tainan: return "臺南市"
        case .kaohsiung: return "高雄市"
        }
    }

    public var shortName: String {
        switch self {
        case .taipei: return "台北"
        case .newtaipei: return "新北"
        case .taoyuan: return "桃園"
        case .taichung: return "台中"
        case .tainan: return "台南"
        case .kaohsiung: return "高雄"
        }
    }

    /// True only for cities whose environmental bureau exposes a real-time vehicle GPS feed.
    public var supportsLiveGPS: Bool {
        switch self {
        case .newtaipei, .taichung, .tainan, .kaohsiung:
            return true
        case .taipei, .taoyuan:
            return false
        }
    }

    public var defaultLatitude: Double {
        switch self {
        case .taipei: return 25.0414
        case .newtaipei: return 25.0168
        case .taoyuan: return 25.0172
        case .taichung: return 24.1628
        case .tainan: return 22.9815
        case .kaohsiung: return 22.6698
        }
    }

    public var defaultLongitude: Double {
        switch self {
        case .taipei: return 121.5519
        case .newtaipei: return 121.4648
        case .taoyuan: return 121.3005
        case .taichung: return 120.6409
        case .tainan: return 120.2229
        case .kaohsiung: return 120.3025
        }
    }

    public var officialEPAURL: URL {
        switch self {
        case .taipei: return URL(string: "https://www.dep.gov.taipei/")!
        case .newtaipei: return URL(string: "https://www.epd.ntpc.gov.tw/")!
        case .taoyuan: return URL(string: "https://route.tyoem.gov.tw/")!
        case .taichung: return URL(string: "https://cleaner.epb.taichung.gov.tw/")!
        case .tainan: return URL(string: "https://clean.tnepb.gov.tw/")!
        case .kaohsiung: return URL(string: "https://www.ksepb.gov.tw/")!
        }
    }

    /// Infer the nearest supported municipality from a coordinate (used for first-launch city pack selection).
    public static func nearest(latitude: Double, longitude: Double) -> CityCode {
        allCases.min { a, b in
            let da = hypot(a.defaultLatitude - latitude, a.defaultLongitude - longitude)
            let db = hypot(b.defaultLatitude - latitude, b.defaultLongitude - longitude)
            return da < db
        } ?? .taipei
    }
}
