// Exact JavaScript port of ios/Shared/Engine (RecyclingRuleEngine, ScheduleCalculator, SpecialScheduleResolver)

export const WORKER_BASE_URL = "https://trashnow-live-proxy.chaogisong.workers.dev";

export const CITIES = {
  taipei: {
    code: "taipei",
    displayName: "臺北市",
    shortName: "台北",
    lat: 25.0414,
    lng: 121.5519,
    supportsLiveGPS: false,
    epaUrl: "https://www.dep.gov.taipei/",
  },
  newtaipei: {
    code: "newtaipei",
    displayName: "新北市",
    shortName: "新北",
    lat: 25.0168,
    lng: 121.4648,
    supportsLiveGPS: true,
    epaUrl: "https://www.epd.ntpc.gov.tw/",
  },
  taoyuan: {
    code: "taoyuan",
    displayName: "桃園市",
    shortName: "桃園",
    lat: 25.0172,
    lng: 121.3005,
    supportsLiveGPS: false,
    epaUrl: "https://route.tyoem.gov.tw/",
  },
  taichung: {
    code: "taichung",
    displayName: "臺中市",
    shortName: "台中",
    lat: 24.1628,
    lng: 120.6409,
    supportsLiveGPS: true,
    epaUrl: "https://cleaner.epb.taichung.gov.tw/",
  },
  tainan: {
    code: "tainan",
    displayName: "臺南市",
    shortName: "台南",
    lat: 22.9815,
    lng: 120.2229,
    supportsLiveGPS: true,
    epaUrl: "https://clean.tnepb.gov.tw/",
  },
  kaohsiung: {
    code: "kaohsiung",
    displayName: "高雄市",
    shortName: "高雄",
    lat: 22.6698,
    lng: 120.3025,
    supportsLiveGPS: true,
    epaUrl: "https://www.ksepb.gov.tw/",
  },
};

export const MASK = {
  MON: 1 << 0,
  TUE: 1 << 1,
  WED: 1 << 2,
  THU: 1 << 3,
  FRI: 1 << 4,
  SAT: 1 << 5,
  SUN: 1 << 6,
};

const TAICHUNG_GROUP_A = new Set(["中區", "東區", "南區", "西區", "北屯區", "南屯區"]);
const TAICHUNG_GROUP_B = new Set(["北區", "西屯區"]);

export const TONE_STYLE = {
  recycleFlat: { color: "var(--tone-flat)", bg: "var(--tone-flat-bg)", border: "var(--tone-flat-border)", icon: "📄" },
  recycleThreeD: { color: "var(--tone-threed)", bg: "var(--tone-threed-bg)", border: "var(--tone-threed-border)", icon: "📦" },
  recycleAll: { color: "var(--tone-all)", bg: "var(--tone-all-bg)", border: "var(--tone-all-border)", icon: "♻️" },
  generalOnly: { color: "var(--tone-general)", bg: "var(--tone-general-bg)", border: "var(--tone-general-border)", icon: "🗑️" },
  restDay: { color: "var(--tone-rest)", bg: "var(--tone-rest-bg)", border: "var(--tone-rest-border)", icon: "🌙" },
  alertSuspended: { color: "var(--tone-alert)", bg: "var(--tone-alert-bg)", border: "var(--tone-alert-border)", icon: "⚠️" },
};

/** Returns Asia/Taipei calendar components regardless of user's device timezone. */
export function taipeiParts(date = new Date()) {
  const shifted = new Date(date.getTime() + 8 * 3600 * 1000);
  const year = shifted.getUTCFullYear();
  const month = shifted.getUTCMonth() + 1;
  const day = shifted.getUTCDate();
  const hour = shifted.getUTCHours();
  const minute = shifted.getUTCMinutes();
  const jsDay = shifted.getUTCDay(); // 0=Sun..6=Sat
  const mask = jsDay === 0 ? MASK.SUN : 1 << (jsDay - 1);
  const iso = `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
  return { year, month, day, hour, minute, jsDay, mask, iso };
}

export function makeTaipeiDate(year, month, day, hour, minute) {
  return new Date(Date.UTC(year, month - 1, day, hour - 8, minute, 0));
}

export function addTaipeiDays(date, days) {
  return new Date(date.getTime() + days * 86400 * 1000);
}

export function resolveSpecialBanner(cityCode, date, holidays, liveAlerts) {
  const { iso } = taipeiParts(date);
  const cityMeta = CITIES[cityCode] || CITIES.taipei;

  const activeAlert = (liveAlerts || []).find(
    (a) => (a.city === "all" || a.city === cityCode) && a.effectiveDate === iso
  );
  if (activeAlert) {
    return {
      title: activeAlert.title,
      shortTag: activeAlert.severity === "suspended" ? "停班課警戒" : "清運異動",
      message: activeAlert.message,
      severity: activeAlert.severity,
      sourceUrl: activeAlert.sourceUrl || cityMeta.epaUrl,
    };
  }

  const holiday = (holidays || []).find((h) => h.date === iso);
  if (holiday) {
    const severity =
      holiday.collectionStatus === "suspended"
        ? "suspended"
        : holiday.collectionStatus === "adjusted"
        ? "warning"
        : "info";
    const shortTag =
      holiday.collectionStatus === "suspended"
        ? "節日停收"
        : holiday.collectionStatus === "adjusted"
        ? "清運調整"
        : "國定假日";
    return {
      title: `今日適逢「${holiday.name}」`,
      shortTag,
      message: holiday.advice,
      severity,
      sourceUrl: cityMeta.epaUrl,
    };
  }

  // Proactive 7-day advance notice for Lunar New Year / major schedule adjustments
  for (let daysAhead = 1; daysAhead <= 7; daysAhead++) {
    const futureIso = taipeiParts(addTaipeiDays(date, daysAhead)).iso;
    const prefix = daysAhead === 1 ? "明日" : `${daysAhead} 天後`;

    const futureAlert = (liveAlerts || []).find(
      (a) => (a.city === "all" || a.city === cityCode) && a.effectiveDate === futureIso
    );
    if (futureAlert) {
      return {
        title: `${prefix}臨時清運公告：${futureAlert.title}`,
        shortTag: `${prefix}異動`,
        message: futureAlert.message,
        severity: "warning",
        sourceUrl: futureAlert.sourceUrl || cityMeta.epaUrl,
      };
    }

    const futureHoliday = (holidays || []).find(
      (h) => h.date === futureIso && h.collectionStatus !== "notice"
    );
    if (futureHoliday) {
      return {
        title: `${prefix}「${futureHoliday.name}」清運異動預告`,
        shortTag: `${prefix}異動`,
        message: futureHoliday.advice,
        severity: "warning",
        sourceUrl: cityMeta.epaUrl,
      };
    }
  }

  return null;
}

export function stayDurationMinutes(stop) {
  if (!stop?.a || !stop?.lv) return null;
  const [h1, m1] = stop.a.split(":").map(Number);
  const [h2, m2] = stop.lv.split(":").map(Number);
  if (!Number.isFinite(h1) || !Number.isFinite(h2)) return null;
  let diff = h2 * 60 + m2 - (h1 * 60 + m1);
  if (diff < 0) diff += 1440;
  return diff > 0 && diff <= 360 ? diff : null;
}

export function computeDaySummary(stop, date, specialBanner = null) {
  if (specialBanner && specialBanner.severity === "suspended") {
    return {
      isCollectionDay: false,
      hasGeneralTrash: false,
      hasFoodWaste: false,
      hasRecycling: false,
      recycleTitle: specialBanner.shortTag,
      recycleSubtitle: specialBanner.title,
      recycleExamples: [specialBanner.message],
      extraNote: `請留意${(CITIES[stop.c] || CITIES.taipei).displayName}環保局最新公告`,
      tone: "alertSuspended",
    };
  }

  const { mask } = taipeiParts(date);
  const gd = stop.gd ?? 59;
  const rd = stop.rd ?? 59;
  const fd = stop.fd ?? 59;
  const hasGarbage = Boolean(gd & mask);
  const hasRecycle = Boolean(rd & mask);
  const hasFood = Boolean(fd & mask);

  if (!hasGarbage && !hasRecycle) {
    return {
      isCollectionDay: false,
      hasGeneralTrash: false,
      hasFoodWaste: false,
      hasRecycling: false,
      recycleTitle: "今日清潔隊例休",
      recycleSubtitle: "停收一般垃圾、資源回收與廚餘",
      recycleExamples: [],
      extraNote: null,
      tone: "restDay",
    };
  }

  if (stop.c === "taipei") {
    if (mask === MASK.MON || mask === MASK.FRI) {
      return {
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
          "其他類（每日皆收）：電池、燈管、安全帽、雨傘、廢食用油",
        ],
        extraNote: "＋其他類（電池・燈管・安全帽・雨傘）",
        tone: "recycleFlat",
      };
    }
    if (mask === MASK.TUE || mask === MASK.THU || mask === MASK.SAT) {
      return {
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
          "其他類（每日皆收）：電池、燈管、安全帽、雨傘、廢食用油",
        ],
        extraNote: "＋其他類（電池・燈管・安全帽・雨傘）",
        tone: "recycleThreeD",
      };
    }
    return {
      isCollectionDay: false,
      hasGeneralTrash: false,
      hasFoodWaste: false,
      hasRecycling: false,
      recycleTitle: "今日例休停收",
      recycleSubtitle: "週三、週日臺北市停收垃圾與回收",
      recycleExamples: [],
      extraNote: null,
      tone: "restDay",
    };
  }

  if (stop.c === "taichung") {
    const isA = TAICHUNG_GROUP_A.has(stop.d);
    const isB = TAICHUNG_GROUP_B.has(stop.d);
    if (isA || isB) {
      if (mask === MASK.MON) {
        return {
          isCollectionDay: true,
          hasGeneralTrash: hasGarbage,
          hasFoodWaste: hasFood,
          hasRecycling: true,
          recycleTitle: "紙類・玻璃容器",
          recycleSubtitle: "報紙紙箱・玻璃瓶（不含紙容器）",
          recycleExamples: ["一般紙類：報紙、紙箱、書本（不含紙便當盒／紙杯）", "玻璃容器：酒瓶、醬油瓶等玻璃瓶罐"],
          extraNote: `${stop.d}分日回收規則`,
          tone: "recycleFlat",
        };
      }
      if (mask === MASK.THU || (isB && mask === MASK.TUE)) {
        return {
          isCollectionDay: true,
          hasGeneralTrash: hasGarbage,
          hasFoodWaste: hasFood,
          hasRecycling: true,
          recycleTitle: "紙・塑膠・金屬容器",
          recycleSubtitle: "紙便當盒・寶特瓶・鐵鋁罐（不含紙類玻璃）",
          recycleExamples: ["紙容器：紙餐盒、紙杯、飲料鋁箔包", "塑膠容器：寶特瓶、鮮奶瓶", "金屬容器：鐵鋁罐、罐頭"],
          extraNote: `${stop.d}分日回收規則`,
          tone: "recycleThreeD",
        };
      }
      if (mask === MASK.SAT) {
        return {
          isCollectionDay: true,
          hasGeneralTrash: hasGarbage,
          hasFoodWaste: hasFood,
          hasRecycling: true,
          recycleTitle: "全品項資源回收",
          recycleSubtitle: "週六所有資源回收物皆收運",
          recycleExamples: ["紙類、紙容器、塑膠、金屬、玻璃、小家電與電池皆可回收"],
          extraNote: "臺中市週六全品項開放回收",
          tone: "recycleAll",
        };
      }
      return {
        isCollectionDay: hasGarbage,
        hasGeneralTrash: hasGarbage,
        hasFoodWaste: hasFood,
        hasRecycling: false,
        recycleTitle: "今日僅收一般垃圾",
        recycleSubtitle: `無資源回收車（依${stop.d}分日排程）`,
        recycleExamples: [],
        extraNote: null,
        tone: "generalOnly",
      };
    }
  }

  if (hasRecycle) {
    return {
      isCollectionDay: true,
      hasGeneralTrash: hasGarbage,
      hasFoodWaste: hasFood,
      hasRecycling: true,
      recycleTitle: "全品項資源回收",
      recycleSubtitle: "紙類・瓶罐・紙容器・塑膠・電池・小家電",
      recycleExamples: [
        "廢紙類與紙容器（請分開打包）",
        "寶特瓶、塑膠容器、鐵鋁罐、玻璃瓶",
        "乾電池、行動電源與燈管請單獨交給清潔人員",
      ],
      extraNote: null,
      tone: "recycleAll",
    };
  }

  return {
    isCollectionDay: hasGarbage,
    hasGeneralTrash: hasGarbage,
    hasFoodWaste: hasFood,
    hasRecycling: false,
    recycleTitle: "今日僅收一般垃圾",
    recycleSubtitle: "本路線今日無資源回收車",
    recycleExamples: [],
    extraNote: null,
    tone: "generalOnly",
  };
}

export function computeNextArrival(stop, now, walkingMinutes, bufferMinutes, holidays, liveAlerts) {
  const todayBanner = resolveSpecialBanner(stop.c, now, holidays, liveAlerts);
  const todaySummary = computeDaySummary(stop, now, todayBanner);
  const [h, m] = (stop.a || "19:30").split(":").map(Number);
  const tp = taipeiParts(now);

  let todayArrival = null;
  if (todaySummary.isCollectionDay) {
    todayArrival = makeTaipeiDate(tp.year, tp.month, tp.day, h, m);
  }

  const passedToday = todayArrival ? now.getTime() - todayArrival.getTime() > 10 * 60 * 1000 : false;
  const activeWindow = todayArrival
    ? todayArrival.getTime() - now.getTime() <= 30 * 60 * 1000 &&
      todayArrival.getTime() - now.getTime() >= -15 * 60 * 1000
    : false;

  const leadMs = (Math.max(0, walkingMinutes) + Math.max(0, bufferMinutes)) * 60 * 1000;

  if (todayArrival && !passedToday) {
    return {
      arrivalDate: todayArrival,
      suggestedDeparture: new Date(todayArrival.getTime() - leadMs),
      isToday: true,
      isPassedToday: false,
      collectionSummary: todaySummary,
      tomorrowPreview: null,
      isWithinActiveLiveWindow: activeWindow,
    };
  }

  for (let offset = 1; offset <= 7; offset++) {
    const candidate = addTaipeiDays(now, offset);
    const b = resolveSpecialBanner(stop.c, candidate, holidays, liveAlerts);
    const s = computeDaySummary(stop, candidate, b);
    if (s.isCollectionDay) {
      const cp = taipeiParts(candidate);
      const nextDate = makeTaipeiDate(cp.year, cp.month, cp.day, h, m);
      return {
        arrivalDate: nextDate,
        suggestedDeparture: new Date(nextDate.getTime() - leadMs),
        isToday: false,
        isPassedToday: passedToday,
        collectionSummary: todaySummary,
        tomorrowPreview: s,
        isWithinActiveLiveWindow: false,
      };
    }
  }

  const fallback = addTaipeiDays(now, 1);
  return {
    arrivalDate: fallback,
    suggestedDeparture: fallback,
    isToday: false,
    isPassedToday: passedToday,
    collectionSummary: todaySummary,
    tomorrowPreview: null,
    isWithinActiveLiveWindow: false,
  };
}

export function computeWeeklySchedule(stop, now = new Date()) {
  const tp = taipeiParts(now);
  const daysFromMon = tp.jsDay === 0 ? 6 : tp.jsDay - 1;
  const monday = addTaipeiDays(now, -daysFromMon);
  const labels = ["週一", "週二", "週三", "週四", "週五", "週六", "週日"];
  return labels.map((label, idx) => {
    const d = addTaipeiDays(monday, idx);
    return {
      label,
      isToday: idx === daysFromMon,
      summary: computeDaySummary(stop, d, null),
    };
  });
}

export function distanceMeters(lat1, lon1, lat2, lon2) {
  const R = 6371000;
  const dLat = ((lat2 - lat1) * Math.PI) / 180;
  const dLon = ((lon2 - lon1) * Math.PI) / 180;
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos((lat1 * Math.PI) / 180) * Math.cos((lat2 * Math.PI) / 180) * Math.sin(dLon / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export function estimateWalkingMinutes(meters) {
  return Math.max(1, Math.min(60, Math.ceil(meters / 75)));
}

export function formatHHmm(date) {
  const { hour, minute } = taipeiParts(date);
  return `${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}`;
}

export function formatCountdown(now, target) {
  const sec = Math.floor((target.getTime() - now.getTime()) / 1000);
  if (sec <= 0) return "即將到達";
  const hours = Math.floor(sec / 3600);
  const mins = Math.floor((sec % 3600) / 60);
  if (hours >= 24) return `${Math.floor(hours / 24)} 天後`;
  if (hours > 0) return `${hours} 小時 ${mins} 分`;
  return `${Math.max(1, mins)} 分鐘`;
}

export function nearestCityCode(lat, lng) {
  let best = "taipei";
  let bestDist = Infinity;
  for (const [code, meta] of Object.entries(CITIES)) {
    const d = Math.hypot(meta.lat - lat, meta.lng - lng);
    if (d < bestDist) {
      bestDist = d;
      best = code;
    }
  }
  return best;
}

/** Fast selector returning up to 5 nearest upcoming stops + ⚡ fastest catchable stop within 5-min walk. */
export function findNearestUpcomingStops(allStops, lat, lng, limit = 5, now = new Date(), holidays = [], liveAlerts = []) {
  if (!allStops?.length) return { stops: [], fastestCatchable: null, hasUpcomingToday: false };

  const tp = taipeiParts(now);
  const nowMins = tp.hour * 60 + tp.minute;
  const cutoffMins = nowMins - 2;
  const city = allStops[0].c;
  const banner = resolveSpecialBanner(city, now, holidays, liveAlerts);
  const suspended = banner?.severity === "suspended";
  const cosLat = Math.cos((lat * Math.PI) / 180);
  const rescueDegDelta = 460 / 111000;

  const upcoming = [];
  let bestRescue = null;

  if (!suspended) {
    for (const s of allStops) {
      const [h, m] = (s.a || "").split(":").map(Number);
      if (!Number.isFinite(h) || !Number.isFinite(m)) continue;
      const arrMins = h * 60 + m;
      const stay = stayDurationMinutes(s);
      const leaveMins = stay ? arrMins + stay : -1;

      const gd = s.gd ?? 59;
      const rd = s.rd ?? 59;
      if (!(gd & tp.mask) && !(rd & tp.mask)) continue;

      const isParked = leaveMins > nowMins && arrMins <= nowMins;
      const isUp = arrMins >= cutoffMins;
      if (!isUp && !isParked) continue;

      const dLat = s.la - lat;
      const dLon = (s.lo - lng) * cosLat;
      upcoming.push({ stop: s, approxSq: dLat * dLat + dLon * dLon, mins: arrMins, isParked });

      if (Math.abs(dLat) <= rescueDegDelta && Math.abs(dLon) <= rescueDegDelta) {
        const meters = distanceMeters(lat, lng, s.la, s.lo);
        const walkMins = estimateWalkingMinutes(meters);
        if (walkMins <= 5) {
          const reachMin = nowMins + walkMins + 1;
          const catchUp = arrMins >= reachMin;
          const catchParked = isParked && leaveMins >= reachMin;
          if (catchParked || catchUp) {
            const waitMins = catchParked ? 0 : Math.max(0, arrMins - nowMins);
            const candidate = {
              stop: s,
              meters,
              walkingMinutes: walkMins,
              minutesUntilArrival: waitMins,
              isCurrentlyParked: catchParked,
              remainingStayMinutes: catchParked ? leaveMins - nowMins : stay,
            };
            if (
              !bestRescue ||
              candidate.minutesUntilArrival < bestRescue.minutesUntilArrival ||
              (candidate.minutesUntilArrival === bestRescue.minutesUntilArrival && candidate.meters < bestRescue.meters)
            ) {
              bestRescue = candidate;
            }
          }
        }
      }
    }
  }

  const source = upcoming.length
    ? upcoming
    : allStops.map((s) => {
        const dLat = s.la - lat;
        const dLon = (s.lo - lng) * cosLat;
        return { stop: s, approxSq: dLat * dLat + dLon * dLon, mins: 0, isParked: false };
      });

  source.sort((a, b) => a.approxSq - b.approxSq);
  const top = source
    .slice(0, Math.max(limit * 3, 15))
    .map((x) => ({
      stop: x.stop,
      meters: distanceMeters(lat, lng, x.stop.la, x.stop.lo),
      isCurrentlyParked: x.isParked,
    }))
    .sort((a, b) => a.meters - b.meters)
    .slice(0, limit);

  return { stops: top, fastestCatchable: bestRescue, hasUpcomingToday: upcoming.length > 0 };
}
