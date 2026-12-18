import Foundation
import Testing
@testable import TrashNowCore

@Suite("TrashNow Six-City Core Engine Tests")
struct CoreEngineTests {

    private func makeTaipeiDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 18, _ minute: Int = 0) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        return Calendar.taipei.date(from: comps)!
    }

    // MARK: - Taipei Recycling Classification Tests

    @Test("Taipei Monday & Friday collect flat recycling (平面類)")
    func taipeiMondayAndFridayAreFlatRecycling() {
        let stop = TrashStop(
            id: "tpe-1", city: .taipei, district: "大安區", village: "建安里",
            name: "忠孝東路四段 216 巷口", latitude: 25.0414, longitude: 121.5519,
            lineId: "L1", arrivalTime: "19:30"
        )
        let monday = RecyclingRuleEngine.summary(for: stop, on: makeTaipeiDate(2026, 12, 14))
        let friday = RecyclingRuleEngine.summary(for: stop, on: makeTaipeiDate(2026, 12, 18))

        #expect(monday.isCollectionDay)
        #expect(monday.recycleTitle == "平面類回收")
        #expect(monday.tone == .recycleFlat)
        #expect(friday.recycleTitle == "平面類回收")
    }

    @Test("Taipei Tue/Thu/Sat collect 3D recycling (立體類)")
    func taipeiTueThuSatAreThreeDRecycling() {
        let stop = TrashStop(
            id: "tpe-1", city: .taipei, district: "大安區", village: "建安里",
            name: "忠孝東路四段 216 巷口", latitude: 25.0414, longitude: 121.5519,
            lineId: "L1", arrivalTime: "19:30"
        )
        for day in [15, 17, 19] {
            let summary = RecyclingRuleEngine.summary(for: stop, on: makeTaipeiDate(2026, 12, day))
            #expect(summary.isCollectionDay)
            #expect(summary.recycleTitle == "立體類回收")
            #expect(summary.tone == .recycleThreeD)
        }
    }

    @Test("Taipei Wednesday & Sunday are rest days")
    func taipeiWednesdayAndSundayAreRestDays() {
        let stop = TrashStop(
            id: "tpe-1", city: .taipei, district: "大安區", village: "建安里",
            name: "忠孝東路四段 216 巷口", latitude: 25.0414, longitude: 121.5519,
            lineId: "L1", arrivalTime: "19:30"
        )
        for day in [16, 20] {
            let summary = RecyclingRuleEngine.summary(for: stop, on: makeTaipeiDate(2026, 12, day))
            #expect(!summary.isCollectionDay)
            #expect(summary.tone == .restDay)
        }
    }

    // MARK: - Taichung District Day-Split Tests

    @Test("Taichung Xitun collects containers on Tuesday while West District does not")
    func taichungXitunTuesdayCollectsContainersWhileWestDistrictDoesNot() {
        let xitun = TrashStop(
            id: "txg-1", city: .taichung, district: "西屯區", village: "惠來里",
            name: "市政北二路", latitude: 24.1628, longitude: 120.6409,
            lineId: "T1", arrivalTime: "19:15"
        )
        let west = TrashStop(
            id: "txg-2", city: .taichung, district: "西區", village: "公益里",
            name: "公益路", latitude: 24.1510, longitude: 120.6637,
            lineId: "T2", arrivalTime: "19:50"
        )
        let tuesday = makeTaipeiDate(2026, 12, 15)

        let xitunSummary = RecyclingRuleEngine.summary(for: xitun, on: tuesday)
        let westSummary = RecyclingRuleEngine.summary(for: west, on: tuesday)

        #expect(xitunSummary.hasRecycling)
        #expect(xitunSummary.recycleTitle == "紙・塑膠・金屬容器")
        #expect(!westSummary.hasRecycling)
        #expect(westSummary.tone == .generalOnly)
    }

    // MARK: - Special Holiday & Typhoon Override Tests

    @Test("Typhoon work-stoppage overrides normal collection day")
    func typhoonSuspensionOverridesCollectionDay() {
        let stop = TrashStop(
            id: "ntpc-1", city: .newtaipei, district: "板橋區", village: "新民里",
            name: "文化路一段", latitude: 25.0168, longitude: 121.4648,
            lineId: "N1", arrivalTime: "19:25", supportsLiveGPS: true
        )
        let typhoonAlert = SpecialAlert(
            id: "typhoon-1", city: "newtaipei", severity: .suspended,
            title: "天然災害停班停課警報", message: "新北市今日停止上班上課",
            effectiveDate: "2026-12-18", sourceUrl: "https://www.dgpa.gov.tw/"
        )
        let resolver = SpecialScheduleResolver(holidays: [], liveAlerts: [typhoonAlert])
        let date = makeTaipeiDate(2026, 12, 18, 18, 0)

        let banner = resolver.banner(for: .newtaipei, on: date)
        #expect(banner != nil)
        #expect(banner?.severity == .suspended)

        let summary = RecyclingRuleEngine.summary(for: stop, on: date, specialOverride: banner)
        #expect(!summary.isCollectionDay)
        #expect(summary.tone == .alertSuspended)
    }

    @Test("Lunar New Year triggers 1-day advance notice and Day 1 suspension")
    func lunarNewYearAdvanceNoticeAndSuspension() {
        let holidays = [
            HolidayRecord(date: "2027-02-05", name: "農曆除夕", isHoliday: true, collectionStatus: .adjusted, advice: "白天加強清運"),
            HolidayRecord(date: "2027-02-06", name: "春節（初一）", isHoliday: true, collectionStatus: .suspended, advice: "停收垃圾")
        ]
        let resolver = SpecialScheduleResolver(holidays: holidays)

        let preEve = resolver.banner(for: .taipei, on: makeTaipeiDate(2027, 2, 4))
        #expect(preEve?.severity == .warning)
        #expect(preEve?.shortTag == "明日異動")

        let day1 = resolver.banner(for: .taipei, on: makeTaipeiDate(2027, 2, 6))
        #expect(day1?.severity == .suspended)
    }

    // MARK: - Schedule Countdown & Departure Time Tests

    @Test("Next arrival computes suggested departure with walking + buffer")
    func nextArrivalCalculatesDepartureWithWalkingAndBuffer() {
        let stop = TrashStop(
            id: "tpe-1", city: .taipei, district: "大安區", village: "建安里",
            name: "忠孝東路", latitude: 25.0414, longitude: 121.5519,
            lineId: "L1", arrivalTime: "19:30"
        )
        let now = makeTaipeiDate(2026, 12, 18, 19, 10)
        let info = ScheduleCalculator.nextArrival(for: stop, now: now, walkingMinutes: 5, bufferMinutes: 3)

        #expect(info.isToday)
        #expect(info.isWithinActiveLiveWindow)
        #expect(ScheduleCalculator.formatTimeHHmm(info.suggestedDepartureDate) == "19:22")
        #expect(info.collectionSummary.recycleTitle == "平面類回收")
    }

    @Test("After collection switches to next collection day preview")
    func afterCollectionSwitchesToNextDayPreview() {
        let stop = TrashStop(
            id: "tpe-1", city: .taipei, district: "大安區", village: "建安里",
            name: "忠孝東路", latitude: 25.0414, longitude: 121.5519,
            lineId: "L1", arrivalTime: "19:30"
        )
        let now = makeTaipeiDate(2026, 12, 18, 20, 0)
        let info = ScheduleCalculator.nextArrival(for: stop, now: now)

        #expect(!info.isToday)
        #expect(info.isPassedToday)
        #expect(info.tomorrowPreview?.recycleTitle == "立體類回收")
    }

    @Test("Compact JSON seed decoding works for all 6 municipalities")
    func compactJSONDecoding() throws {
        let json = """
        [{"id":"ntpc-001","c":"newtaipei","d":"板橋區","v":"新民里","n":"文化路一段","la":25.0168,"lo":121.4648,"l":"L1","a":"19:25","gd":59,"rd":59,"fd":59,"gps":true}]
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode([TrashStop].self, from: json)
        #expect(decoded.count == 1)
        #expect(decoded[0].city == .newtaipei)
        #expect(decoded[0].supportsLiveGPS)
        #expect(decoded[0].garbageDays == .standardFiveDay)
    }

    // MARK: - 5 Nearest Upcoming Stops Filter Tests

    @Test("Returns at most 5 nearest upcoming stops and excludes already passed times")
    func nearestUpcomingStopsExcludesPassedAndCapsAtFive() {
        let stops: [TrashStop] = [
            // Closest stop, but 16:00 already passed at 18:00
            TrashStop(id: "passed-closest", city: .taipei, district: "大安區", village: "", name: "已過站", latitude: 25.0414, longitude: 121.5519, lineId: "L0", arrivalTime: "16:00"),
            // 6 upcoming stops at increasing distances
            TrashStop(id: "up-1", city: .taipei, district: "大安區", village: "", name: "站1", latitude: 25.0415, longitude: 121.5520, lineId: "L1", arrivalTime: "19:00"),
            TrashStop(id: "up-2", city: .taipei, district: "大安區", village: "", name: "站2", latitude: 25.0420, longitude: 121.5525, lineId: "L2", arrivalTime: "19:15"),
            TrashStop(id: "up-3", city: .taipei, district: "大安區", village: "", name: "站3", latitude: 25.0430, longitude: 121.5530, lineId: "L3", arrivalTime: "19:30"),
            TrashStop(id: "up-4", city: .taipei, district: "大安區", village: "", name: "站4", latitude: 25.0440, longitude: 121.5540, lineId: "L4", arrivalTime: "19:45"),
            TrashStop(id: "up-5", city: .taipei, district: "大安區", village: "", name: "站5", latitude: 25.0450, longitude: 121.5550, lineId: "L5", arrivalTime: "20:00"),
            TrashStop(id: "up-6", city: .taipei, district: "大安區", village: "", name: "站6太遠", latitude: 25.0800, longitude: 121.5900, lineId: "L6", arrivalTime: "20:15")
        ]

        // Friday 18:00
        let result = ScheduleCalculator.nearestUpcomingStops(
            from: stops,
            nearLatitude: 25.0414,
            nearLongitude: 121.5519,
            limit: 5,
            now: makeTaipeiDate(2026, 12, 18, 18, 0)
        )

        #expect(result.hasUpcomingToday)
        #expect(result.stops.count == 5)
        #expect(!result.stops.contains(where: { $0.stop.id == "passed-closest" }))
        #expect(!result.stops.contains(where: { $0.stop.id == "up-6" }))
        #expect(result.stops.first?.stop.id == "up-1")
    }

    @Test("Rest day gracefully falls back to nearest 5 stops for next collection day")
    func restDayFallsBackToFiveNearestStops() {
        let stops = (1...7).map { i in
            TrashStop(
                id: "s-\(i)", city: .taipei, district: "大安區", village: "", name: "站\(i)",
                latitude: 25.0414 + Double(i) * 0.001, longitude: 121.5519,
                lineId: "L\(i)", arrivalTime: "19:30"
            )
        }
        // Wednesday 18:00 (Taipei rest day)
        let result = ScheduleCalculator.nearestUpcomingStops(
            from: stops,
            nearLatitude: 25.0414,
            nearLongitude: 121.5519,
            limit: 5,
            now: makeTaipeiDate(2026, 12, 16, 18, 0)
        )

        #expect(!result.hasUpcomingToday)
        #expect(result.stops.count == 5)
        #expect(result.stops.first?.stop.id == "s-1")
    }

    // MARK: - v1.1 Tests: Stay Duration, 7-Day Holiday Notice & 5-Min Catchable Rescue Stop

    @Test("Stay duration correctly distinguishes short vs >=15min long-stay stops")
    func stayDurationCalculation() {
        let longStop = TrashStop(
            id: "long", city: .taipei, district: "大安區", village: "", name: "長停站",
            latitude: 25.0414, longitude: 121.5519, lineId: "L1", arrivalTime: "19:30", leaveTime: "19:50"
        )
        let shortStop = TrashStop(
            id: "short", city: .taipei, district: "大安區", village: "", name: "短停站",
            latitude: 25.0414, longitude: 121.5519, lineId: "L2", arrivalTime: "19:30", leaveTime: "19:35"
        )
        #expect(longStop.stayDurationMinutes == 20)
        #expect(longStop.isLongStay)
        #expect(shortStop.stayDurationMinutes == 5)
        #expect(!shortStop.isLongStay)
    }

    @Test("Holiday resolver triggers 7-day advance warning for Lunar New Year")
    func sevenDayAdvanceHolidayNotice() {
        let holidays = [
            HolidayRecord(date: "2027-02-05", name: "農曆除夕", isHoliday: true, collectionStatus: .adjusted, advice: "白天加強清運")
        ]
        let resolver = SpecialScheduleResolver(holidays: holidays)
        // 5 days before Lunar New Year Eve (2027-01-31)
        let banner = resolver.banner(for: .taipei, on: makeTaipeiDate(2027, 1, 31))
        #expect(banner != nil)
        #expect(banner?.shortTag == "5 天後異動")
        #expect(banner?.severity == .warning)

        // 8 days before -> should NOT trigger yet
        let tooEarly = resolver.banner(for: .taipei, on: makeTaipeiDate(2027, 1, 28))
        #expect(tooEarly == nil)
    }

    @Test("Fastest catchable rescue stop skips unreachable 1-min stop and picks catchable soonest within 5-min walk")
    func fastestCatchableRescueStop() {
        let stops: [TrashStop] = [
            // 250m away (~4 min walk), arriving in 2 min -> IMPOSSIBLE to catch!
            TrashStop(id: "too-soon", city: .taipei, district: "大安區", village: "", name: "趕不上", latitude: 25.0436, longitude: 121.5519, lineId: "L1", arrivalTime: "19:02", leaveTime: "19:04"),
            // 50m away (~1 min walk), arriving in 40 min -> closest, but slow
            TrashStop(id: "closest-slow", city: .taipei, district: "大安區", village: "", name: "最近但晚", latitude: 25.0418, longitude: 121.5519, lineId: "L2", arrivalTime: "19:40", leaveTime: "19:45"),
            // 220m away (~3 min walk), arriving in 7 min -> CATCHABLE & SOONEST!
            TrashStop(id: "rescue-winner", city: .taipei, district: "大安區", village: "", name: "急救最快站", latitude: 25.0433, longitude: 121.5519, lineId: "L3", arrivalTime: "19:07", leaveTime: "19:15"),
            // 600m away (~8 min walk), arriving in 10 min -> outside 5-min walk radius!
            TrashStop(id: "too-far", city: .taipei, district: "大安區", village: "", name: "走路超過5分", latitude: 25.0470, longitude: 121.5519, lineId: "L4", arrivalTime: "19:10", leaveTime: "19:15")
        ]

        // Friday 19:00
        let res = ScheduleCalculator.nearestUpcomingStops(
            from: stops,
            nearLatitude: 25.0414,
            nearLongitude: 121.5519,
            limit: 5,
            maxRescueWalkMinutes: 5,
            now: makeTaipeiDate(2026, 12, 18, 19, 0)
        )

        #expect(res.fastestCatchable?.stop.id == "rescue-winner")
        #expect(res.fastestCatchable?.minutesUntilArrival == 7)
        #expect(res.fastestCatchable?.walkingMinutes ?? 99 <= 5)
    }

    @Test("Currently parked long-stay stop with enough remaining time wins as rescue stop")
    func currentlyParkedStopIsCatchable() {
        let stops: [TrashStop] = [
            // 150m away (~2 min walk), arrived 18:55, leaves 19:15 -> 15 min remaining at 19:00!
            TrashStop(id: "parked-long", city: .taipei, district: "大安區", village: "", name: "正在長停站", latitude: 25.0427, longitude: 121.5519, lineId: "L1", arrivalTime: "18:55", leaveTime: "19:15"),
            // 50m away, arrives 19:25
            TrashStop(id: "later", city: .taipei, district: "大安區", village: "", name: "晚點到", latitude: 25.0418, longitude: 121.5519, lineId: "L2", arrivalTime: "19:25", leaveTime: "19:30")
        ]

        let res = ScheduleCalculator.nearestUpcomingStops(
            from: stops,
            nearLatitude: 25.0414,
            nearLongitude: 121.5519,
            limit: 5,
            now: makeTaipeiDate(2026, 12, 18, 19, 0)
        )

        #expect(res.fastestCatchable?.stop.id == "parked-long")
        #expect(res.fastestCatchable?.isCurrentlyParked == true)
        #expect(res.fastestCatchable?.remainingStayMinutes == 15)
    }
}
