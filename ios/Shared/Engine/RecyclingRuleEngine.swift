import Foundation

public enum CollectionTone: String, Codable, Hashable, Sendable {
    case recycleFlat     // 平面類（翠綠）
    case recycleThreeD   // 立體類（科技藍）
    case recycleAll      // 全品項資源回收（青綠）
    case generalOnly     // 僅收一般垃圾（琥珀黃）
    case restDay         // 例休／停收（中性灰）
    case alertSuspended  // 颱風／春節停收（警示紅）
}

public struct DayCollectionSummary: Codable, Hashable, Sendable {
    public let date: Date
    public let isCollectionDay: Bool
    public let hasGeneralTrash: Bool
    public let hasFoodWaste: Bool
    public let hasRecycling: Bool
    /// Primary label shown prominently on Home Card, Widget, and Dynamic Island (e.g. "平面類回收", "立體類回收", "今日停收").
    public let recycleTitle: String
    /// Short comma-separated examples (e.g. "廢紙・乾淨舊衣・乾淨塑膠袋").
    public let recycleSubtitle: String
    /// Detailed bullet items when user taps to expand.
    public let recycleExamples: [String]
    /// Additional note (e.g. Taipei's "其他類：電池、燈管、安全帽亦收").
    public let extraNote: String?
    public let tone: CollectionTone

    public init(
        date: Date,
        isCollectionDay: Bool,
        hasGeneralTrash: Bool,
        hasFoodWaste: Bool,
        hasRecycling: Bool,
        recycleTitle: String,
        recycleSubtitle: String,
        recycleExamples: [String],
        extraNote: String? = nil,
        tone: CollectionTone
    ) {
        self.date = date
        self.isCollectionDay = isCollectionDay
        self.hasGeneralTrash = hasGeneralTrash
        self.hasFoodWaste = hasFoodWaste
        self.hasRecycling = hasRecycling
        self.recycleTitle = recycleTitle
        self.recycleSubtitle = recycleSubtitle
        self.recycleExamples = recycleExamples
        self.extraNote = extraNote
        self.tone = tone
    }
}

/// Six-Municipality (六都) offline recycling classification engine.
/// Encodes Taipei citywide flat/3D day-split, Taichung district day-split, and route-based rules for New Taipei, Taoyuan, Tainan, and Kaohsiung.
public enum RecyclingRuleEngine {

    private static let taichungGroupA: Set<String> = ["中區", "東區", "南區", "西區", "北屯區", "南屯區"]
    private static let taichungGroupB: Set<String> = ["北區", "西屯區"]

    public static func summary(
        for stop: TrashStop,
        on date: Date,
        specialOverride: SpecialDayBanner? = nil,
        calendar: Calendar = .taipei
    ) -> DayCollectionSummary {
        // 1. Special suspension override (Typhoon work stoppage or Lunar New Year Day 1-3)
        if let override = specialOverride, override.severity == .suspended {
            return DayCollectionSummary(
                date: date,
                isCollectionDay: false,
                hasGeneralTrash: false,
                hasFoodWaste: false,
                hasRecycling: false,
                recycleTitle: override.shortTag,
                recycleSubtitle: override.title,
                recycleExamples: [override.message],
                extraNote: "請留意\(stop.city.displayName)環保局最新公告",
                tone: .alertSuspended
            )
        }

        let mask = WeekdayMask.from(date: date, calendar: calendar)
        let hasGarbage = stop.garbageDays.contains(mask)
        let hasFood = stop.foodWasteDays.contains(mask)
        let hasRecycle = stop.recycleDays.contains(mask)

        // Regular rest day (typically Wed / Sun)
        if !hasGarbage && !hasRecycle {
            return DayCollectionSummary(
                date: date,
                isCollectionDay: false,
                hasGeneralTrash: false,
                hasFoodWaste: false,
                hasRecycling: false,
                recycleTitle: "今日清潔隊例休",
                recycleSubtitle: "停收一般垃圾、資源回收與廚餘",
                recycleExamples: [],
                extraNote: nil,
                tone: .restDay
            )
        }

        switch stop.city {
        case .taipei:
            return taipeiSummary(date: date, mask: mask, hasGarbage: hasGarbage, hasFood: hasFood)

        case .taichung:
            return taichungSummary(stop: stop, date: date, mask: mask, hasGarbage: hasGarbage, hasFood: hasFood, hasRecycle: hasRecycle)

        case .newtaipei, .taoyuan, .tainan, .kaohsiung:
            return routeBasedSummary(date: date, hasGarbage: hasGarbage, hasFood: hasFood, hasRecycle: hasRecycle)
        }
    }

    /// Finds the next collection day's summary (starting from tomorrow) for "明日／下次預告".
    public static func nextCollectionPreview(
        for stop: TrashStop,
        after date: Date,
        resolver: SpecialScheduleResolver? = nil,
        calendar: Calendar = .taipei
    ) -> DayCollectionSummary? {
        for offset in 1...7 {
            guard let candidate = calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            let banner = resolver?.banner(for: stop.city, on: candidate, calendar: calendar)
            let daySummary = summary(for: stop, on: candidate, specialOverride: banner, calendar: calendar)
            if daySummary.isCollectionDay {
                return daySummary
            }
        }
        return nil
    }

    // MARK: - City-Specific Rules

    private static func taipeiSummary(
        date: Date,
        mask: WeekdayMask,
        hasGarbage: Bool,
        hasFood: Bool
    ) -> DayCollectionSummary {
        if mask == .monday || mask == .friday {
            return DayCollectionSummary(
                date: date,
                isCollectionDay: true,
                hasGeneralTrash: hasGarbage,
                hasFoodWaste: hasFood,
                hasRecycling: true,
                recycleTitle: "平面類回收",
                recycleSubtitle: "廢紙・乾淨舊衣・乾淨塑膠袋",
                recycleExamples: [
                    "廢紙類：報紙、雜誌、紙箱、紙袋（請攤平綁好）",
                    "乾淨舊衣：不含發霉破損、貼身內褲襪子",
                    "乾淨塑膠袋：無油漬湯汁，打結集中",
                    "其他類（每日皆收）：電池、燈管、安全帽、雨傘、廢食用油"
                ],
                extraNote: "＋其他類（電池・燈管・安全帽・雨傘）",
                tone: .recycleFlat
            )
        }

        if mask == .tuesday || mask == .thursday || mask == .saturday {
            return DayCollectionSummary(
                date: date,
                isCollectionDay: true,
                hasGeneralTrash: hasGarbage,
                hasFoodWaste: hasFood,
                hasRecycling: true,
                recycleTitle: "立體類回收",
                recycleSubtitle: "瓶罐・紙容器・小家電・廢塑膠",
                recycleExamples: [
                    "各類瓶罐：寶特瓶、玻璃瓶、鐵鋁罐",
                    "紙容器：紙便當盒、紙杯、牛奶盒、鋁箔包（非廢紙！）",
                    "小家電與 3C：吹風機、電風扇、手機、鍵盤滑鼠",
                    "廢塑膠、廢金屬、乾淨保麗龍餐具",
                    "其他類（每日皆收）：電池、燈管、安全帽、雨傘、廢食用油"
                ],
                extraNote: "＋其他類（電池・燈管・安全帽・雨傘）",
                tone: .recycleThreeD
            )
        }

        return DayCollectionSummary(
            date: date,
            isCollectionDay: false,
            hasGeneralTrash: false,
            hasFoodWaste: false,
            hasRecycling: false,
            recycleTitle: "今日例休停收",
            recycleSubtitle: "週三、週日臺北市停收垃圾與回收",
            recycleExamples: [],
            extraNote: nil,
            tone: .restDay
        )
    }

    private static func taichungSummary(
        stop: TrashStop,
        date: Date,
        mask: WeekdayMask,
        hasGarbage: Bool,
        hasFood: Bool,
        hasRecycle: Bool
    ) -> DayCollectionSummary {
        let isGroupA = taichungGroupA.contains(stop.district)
        let isGroupB = taichungGroupB.contains(stop.district)

        if isGroupA || isGroupB {
            if mask == .monday {
                return DayCollectionSummary(
                    date: date,
                    isCollectionDay: true,
                    hasGeneralTrash: hasGarbage,
                    hasFoodWaste: hasFood,
                    hasRecycling: true,
                    recycleTitle: "紙類・玻璃容器",
                    recycleSubtitle: "報紙紙箱・玻璃瓶（不含紙容器）",
                    recycleExamples: [
                        "一般紙類：報紙、紙箱、書本（不含紙便當盒/紙杯）",
                        "玻璃容器：酒瓶、醬油瓶等玻璃瓶罐"
                    ],
                    extraNote: "\(stop.district)分日回收規則",
                    tone: .recycleFlat
                )
            }
            if mask == .thursday || (isGroupB && mask == .tuesday) {
                return DayCollectionSummary(
                    date: date,
                    isCollectionDay: true,
                    hasGeneralTrash: hasGarbage,
                    hasFoodWaste: hasFood,
                    hasRecycling: true,
                    recycleTitle: "紙・塑膠・金屬容器",
                    recycleSubtitle: "紙便當盒・寶特瓶・鐵鋁罐（不含紙類玻璃）",
                    recycleExamples: [
                        "紙容器：紙餐盒、紙杯、飲料鋁箔包",
                        "塑膠容器：寶特瓶、鮮奶瓶、清潔劑瓶",
                        "金屬容器：鐵鋁罐、罐頭"
                    ],
                    extraNote: "\(stop.district)分日回收規則",
                    tone: .recycleThreeD
                )
            }
            if mask == .saturday {
                return DayCollectionSummary(
                    date: date,
                    isCollectionDay: true,
                    hasGeneralTrash: hasGarbage,
                    hasFoodWaste: hasFood,
                    hasRecycling: true,
                    recycleTitle: "全品項資源回收",
                    recycleSubtitle: "週六所有資源回收物皆收運",
                    recycleExamples: [
                        "紙類、紙容器、塑膠、金屬、玻璃、小家電與電池皆可回收"
                    ],
                    extraNote: "臺中市週六全品項開放回收",
                    tone: .recycleAll
                )
            }
            return DayCollectionSummary(
                date: date,
                isCollectionDay: hasGarbage,
                hasGeneralTrash: hasGarbage,
                hasFoodWaste: hasFood,
                hasRecycling: false,
                recycleTitle: "今日僅收一般垃圾",
                recycleSubtitle: "無資源回收車（依\(stop.district)分日排程）",
                recycleExamples: [],
                extraNote: nil,
                tone: .generalOnly
            )
        }

        return routeBasedSummary(date: date, hasGarbage: hasGarbage, hasFood: hasFood, hasRecycle: hasRecycle)
    }

    private static func routeBasedSummary(
        date: Date,
        hasGarbage: Bool,
        hasFood: Bool,
        hasRecycle: Bool
    ) -> DayCollectionSummary {
        if hasRecycle {
            return DayCollectionSummary(
                date: date,
                isCollectionDay: true,
                hasGeneralTrash: hasGarbage,
                hasFoodWaste: hasFood,
                hasRecycling: true,
                recycleTitle: "全品項資源回收",
                recycleSubtitle: "紙類・瓶罐・紙容器・塑膠・電池・小家電",
                recycleExamples: [
                    "廢紙類與紙容器（請分開打包）",
                    "寶特瓶、塑膠容器、鐵鋁罐、玻璃瓶",
                    "乾電池、行動電源與燈管請單獨交給清潔人員"
                ],
                extraNote: nil,
                tone: .recycleAll
            )
        }
        return DayCollectionSummary(
            date: date,
            isCollectionDay: hasGarbage,
            hasGeneralTrash: hasGarbage,
            hasFoodWaste: hasFood,
            hasRecycling: false,
            recycleTitle: "今日僅收一般垃圾",
            recycleSubtitle: "本路線今日無資源回收車",
            recycleExamples: [],
            extraNote: nil,
            tone: .generalOnly
        )
    }
}
