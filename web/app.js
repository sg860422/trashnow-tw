import {
  CITIES,
  TONE_STYLE,
  WORKER_BASE_URL,
  computeNextArrival,
  computeWeeklySchedule,
  distanceMeters,
  estimateWalkingMinutes,
  findNearestUpcomingStops,
  formatCountdown,
  formatHHmm,
  nearestCityCode,
  resolveSpecialBanner,
  stayDurationMinutes,
} from "./engine.js";

const STORAGE = {
  city: "trashnow.city",
  favs: "trashnow.favs",
  buffer: "trashnow.buffer",
  selectedStop: "trashnow.selectedStop",
};

const BUCKET_META = {
  flat: { title: "平面類回收", color: "var(--tone-flat)", bg: "var(--tone-flat-bg)", hint: "臺北市：每週一、五收運" },
  threeD: { title: "立體類回收", color: "var(--tone-threed)", bg: "var(--tone-threed-bg)", hint: "臺北市：每週二、四、六收運" },
  other: { title: "其他類回收", color: "var(--bucket-other)", bg: "rgba(176,120,255,0.16)", hint: "臺北市：每週一、二、四、五、六皆收" },
  general: { title: "一般垃圾", color: "var(--tone-general)", bg: "var(--tone-general-bg)", hint: "裝入專用袋丟入一般垃圾車" },
  foodWaste: { title: "廚餘", color: "var(--bucket-food)", bg: "rgba(190,145,95,0.18)", hint: "瀝乾水分倒入廚餘桶" },
};

const state = {
  city: localStorage.getItem(STORAGE.city) || "taipei",
  stops: [],
  nearbyFive: [],
  fastestCatchable: null,
  hasUpcomingToday: true,
  selectedStop: null,
  favorites: new Set(JSON.parse(localStorage.getItem(STORAGE.favs) || "[]")),
  bufferMinutes: Number(localStorage.getItem(STORAGE.buffer) ?? 3),
  userCoord: null,
  holidays: [],
  liveAlerts: [],
  recycleItems: [],
  liveSnapshot: null,
  recycleFilter: null,
  sheetState: "half",
  reminderTimerId: null,
  reminderStopId: null,
  selectedFromSearch: false,
};

// Map setup — Official Taiwan NLSC EMAP (內政部國土測繪中心臺灣通用電子地圖): 100% free, no API key, crisp Traditional Chinese street/alley labels
const tileUrl = "https://wmts.nlsc.gov.tw/wmts/EMAP/default/GoogleMapsCompatible/{z}/{y}/{x}";

const map = L.map("map", { zoomControl: false, attributionControl: true }).setView([25.0414, 121.5519], 15);
L.tileLayer(tileUrl, {
  maxZoom: 19,
  maxNativeZoom: 18,
  attribution: "&copy; 內政部國土測繪中心",
}).addTo(map);

const stopLayer = L.layerGroup().addTo(map);
const truckLayer = L.layerGroup().addTo(map);
let userMarker = null;

// DOM refs
const citySelect = document.getElementById("citySelect");
const specialBannerEl = document.getElementById("specialBanner");
const bottomSheet = document.getElementById("bottomSheet");
const sheetContent = document.getElementById("sheetContent");

function saveState() {
  localStorage.setItem(STORAGE.city, state.city);
  localStorage.setItem(STORAGE.favs, JSON.stringify([...state.favorites]));
  localStorage.setItem(STORAGE.buffer, String(state.bufferMinutes));
  if (state.selectedStop) {
    localStorage.setItem(STORAGE.selectedStop, state.selectedStop.id);
  }
}

function escapeHtml(str) {
  return String(str ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

async function fetchJsonSafe(url, fallback = null) {
  try {
    const resp = await fetch(url);
    if (!resp.ok) return fallback;
    return await resp.json();
  } catch {
    return fallback;
  }
}

async function loadCity(cityCode, centerToStop = true) {
  state.city = cityCode;
  citySelect.value = cityCode;
  saveState();

  sheetContent.innerHTML = `<div class="loading-state">正在載入${CITIES[cityCode].displayName}清運點…</div>`;
  const stops = (await fetchJsonSafe(`./stops/${cityCode}.json`, [])) || [];
  state.stops = stops;

  const refLat = state.userCoord?.lat ?? CITIES[cityCode].lat;
  const refLng = state.userCoord?.lng ?? CITIES[cityCode].lng;
  const res = findNearestUpcomingStops(stops, refLat, refLng, 5, new Date(), state.holidays, state.liveAlerts);
  state.nearbyFive = res.stops;
  state.fastestCatchable = res.fastestCatchable;
  state.hasUpcomingToday = res.hasUpcomingToday;

  const chosen = res.stops[0]?.stop || stops[0] || null;
  state.selectedStop = chosen;

  if (chosen && centerToStop) {
    const pts = res.stops.map((x) => [x.stop.la, x.stop.lo]);
    if (res.fastestCatchable) pts.push([res.fastestCatchable.stop.la, res.fastestCatchable.stop.lo]);
    if (state.userCoord) pts.push([state.userCoord.lat, state.userCoord.lng]);
    if (pts.length > 1) {
      map.fitBounds(pts, { paddingTopLeft: [36, 90], paddingBottomRight: [36, 360], maxZoom: 16 });
    } else {
      map.setView([chosen.la, chosen.lo], 16, { animate: true });
    }
  } else if (centerToStop) {
    map.setView([CITIES[cityCode].lat, CITIES[cityCode].lng], 14);
  }

  renderVisibleStops();
  renderSpecialBanner();
  renderSheet();
  await refreshLiveTrucks(true);
}

function findNearestStop(lat, lng, list = state.stops) {
  let best = null;
  let bestD = Infinity;
  for (const s of list) {
    const d = distanceMeters(lat, lng, s.la, s.lo);
    if (d < bestD) {
      bestD = d;
      best = s;
    }
  }
  return best;
}

/** Strictly renders nearest 5 upcoming stops + ⚡ fastest catchable rescue stop (+ selectedStop if searched). */
function renderVisibleStops() {
  stopLayer.clearLayers();
  const displayList = state.nearbyFive.map((x) => x.stop);
  if (state.fastestCatchable && !displayList.some((s) => s.id === state.fastestCatchable.stop.id)) {
    displayList.unshift(state.fastestCatchable.stop);
  }
  if (state.selectedStop && !displayList.some((s) => s.id === state.selectedStop.id)) {
    displayList.unshift(state.selectedStop);
  }

  for (const stop of displayList) {
    const isSel = state.selectedStop?.id === stop.id;
    const isFav = state.favorites.has(stop.id);
    const isRescue = state.fastestCatchable?.stop.id === stop.id;
    const stay = stayDurationMinutes(stop);
    const stayTag = stay && stay >= 15 ? `・停${stay}分` : "";
    const bg = isRescue ? "#F57A0F" : isSel ? "#1A9E61" : isFav ? "#FF9500" : "#FFFFFF";
    const fg = isRescue || isSel || isFav ? "#FFFFFF" : "#111214";
    const prefix = isRescue ? "⚡ " : isFav ? "★ " : "";
    const timeLabel = isRescue && state.fastestCatchable?.isCurrentlyParked ? "停靠中" : stop.a;
    const icon = L.divIcon({
      className: "",
      html: `<div style="background:${bg};color:${fg};border:2px solid ${isSel || isRescue ? "#FFF" : "#1A9E61"};padding:3px 9px;border-radius:999px;font-size:12px;font-weight:700;white-space:nowrap;box-shadow:0 3px 10px ${isRescue ? "rgba(245,122,15,0.45)" : "rgba(0,0,0,0.22)"};font-variant-numeric:tabular-nums;">${prefix}${escapeHtml(timeLabel)}${stayTag}</div>`,
      iconSize: [74, 28],
      iconAnchor: [37, 14],
    });
    const marker = L.marker([stop.la, stop.lo], { icon, zIndexOffset: isRescue ? 950 : isSel ? 900 : isFav ? 500 : 100 });
    marker.on("click", () => selectStop(stop, true));
    marker.addTo(stopLayer);
  }
}

function renderLiveTrucks() {
  truckLayer.clearLayers();
  const trucks = state.liveSnapshot?.trucks || [];
  for (const t of trucks) {
    const icon = L.divIcon({
      className: "",
      html: `<div class="truck-pin">🚚</div>`,
      iconSize: [34, 34],
      iconAnchor: [17, 17],
    });
    L.marker([t.lat, t.lng], { icon, zIndexOffset: 1000 })
      .bindPopup(`<b>垃圾車 ${escapeHtml(t.car)}</b><br/>${escapeHtml(t.location || t.lineId)}`)
      .addTo(truckLayer);
  }
}

function evaluateTrust(stop) {
  const snap = state.liveSnapshot;
  if (!snap || !snap.liveSupported) {
    return { isLive: false, text: "表定預估" };
  }
  const matched =
    snap.trucks.find((t) => t.lineId && t.lineId === stop.l) ||
    snap.trucks.find((t) => distanceMeters(stop.la, stop.lo, t.lat, t.lng) <= 1500);
  if (!matched) {
    return { isLive: false, text: "表定預估" };
  }
  const age = Math.max(1, Math.floor(Date.now() / 1000 - snap.fetchedAt));
  if (age > 300) return { isLive: false, text: "表定預估" };
  return { isLive: true, text: `即時 GPS・${age < 60 ? `${age}秒前` : `${Math.floor(age / 60)}分前`}` };
}

function walkingMinutesFor(stop) {
  if (!state.userCoord) return 3;
  const m = distanceMeters(state.userCoord.lat, state.userCoord.lng, stop.la, stop.lo);
  return estimateWalkingMinutes(m);
}

function selectStop(stop, centerMap = true, fromSearch = false) {
  state.selectedStop = stop;
  state.selectedFromSearch = fromSearch;
  saveState();
  if (centerMap) {
    map.setView([stop.la, stop.lo], Math.max(map.getZoom(), 16), { animate: true });
  }
  renderVisibleStops();
  renderSheet();
}

function renderSpecialBanner() {
  const banner = resolveSpecialBanner(state.city, new Date(), state.holidays, state.liveAlerts);
  if (!banner) {
    specialBannerEl.classList.add("hidden");
    return;
  }
  specialBannerEl.className = `special-banner ${banner.severity === "suspended" ? "suspended" : ""}`;
  specialBannerEl.innerHTML = `
    <div>${banner.severity === "suspended" ? "⚠️" : "📅"}</div>
    <div>
      <div class="banner-title">${escapeHtml(banner.title)}</div>
      <div class="banner-msg">${escapeHtml(banner.message)}</div>
    </div>
  `;
}

function renderSheet() {
  const stop = state.selectedStop;
  if (!stop) {
    sheetContent.innerHTML = `<div class="loading-state">點擊地圖標記或搜尋地址以查看清運時間。</div>`;
    return;
  }

  const now = new Date();
  const walkMins = walkingMinutesFor(stop);
  const info = computeNextArrival(stop, now, walkMins, state.bufferMinutes, state.holidays, state.liveAlerts);
  const trust = evaluateTrust(stop);
  const displaySummary = info.isToday ? info.collectionSummary : info.tomorrowPreview || info.collectionSummary;
  const tone = TONE_STYLE[displaySummary.tone] || TONE_STYLE.recycleAll;
  const isFav = state.favorites.has(stop.id);
  const isReminding = state.reminderStopId === stop.id;
  const cityMeta = CITIES[stop.c] || CITIES.taipei;
  const locText = [cityMeta.displayName, stop.d, stop.v].filter(Boolean).join(" ");
  const stay = stayDurationMinutes(stop);
  const rescue = state.fastestCatchable;
  const isRescue = rescue?.stop.id === stop.id;
  const isRescueParked = isRescue && rescue?.isCurrentlyParked;
  const isNearestRoutine = state.nearbyFive[0]?.stop.id === stop.id;
  const navMode =
    isRescue && (!isFav || isRescueParked)
      ? "rescue"
      : !isFav && (state.selectedFromSearch || (!isNearestRoutine && walkMins >= 3))
      ? "highlighted"
      : "subtle";
  const appleMapsUrl = `https://maps.apple.com/?daddr=${stop.la},${stop.lo}&dirflg=w`;

  const quickStops = state.nearbyFive.filter((x) => x.stop.id !== rescue?.stop.id);

  sheetContent.innerHTML = `
    <div class="stop-header">
      <div>
        <h1 class="stop-title">${escapeHtml(stop.n)}</h1>
        <div class="stop-meta">
          <span>${escapeHtml(locText)}</span>
          <span>·</span>
          <span class="trust-pill ${trust.isLive ? "live" : ""}">
            <span class="trust-dot"></span>${escapeHtml(trust.text)}
          </span>
        </div>
      </div>
      <button id="favToggleBtn" class="fav-btn ${isFav ? "active" : ""}" type="button" aria-label="收藏此清運點">
        ${isFav ? "★" : "☆"}
      </button>
    </div>

    <div class="hero-row">
      <div>
        <div class="hero-label" style="${isRescueParked ? "color:var(--rescue);font-weight:700" : ""}">
          ${isRescueParked ? "垃圾車停靠中・趕快出門！" : info.isToday ? "下一班垃圾車" : info.isPassedToday ? "今日已過站・下次收運" : "今日停收・下次收運"}
        </div>
        <div class="hero-time-line">
          <span class="hero-countdown" style="${isRescueParked ? "color:var(--rescue)" : ""}">
            ${isRescueParked && rescue?.remainingStayMinutes ? `剩 ${rescue.remainingStayMinutes} 分離開` : escapeHtml(formatCountdown(now, info.arrivalDate))}
          </span>
          <span class="hero-scheduled">表定 ${escapeHtml(stop.a)}</span>
        </div>
        ${
          stay
            ? `<div style="margin-top:4px;font-size:12px;font-weight:600;color:${stay >= 15 ? "var(--accent)" : "var(--text-secondary)"}">${
                stay >= 15 ? "⏳ 寬裕長停" : "⏱ 停留約"
              } ${stay} 分鐘${stop.lv ? `（${escapeHtml(stop.a)}–${escapeHtml(stop.lv)}）` : ""}</div>`
            : ""
        }
      </div>
      <div class="depart-col">
        ${
          navMode === "subtle"
            ? `<a href="${appleMapsUrl}" target="_blank" rel="noopener" class="walk-nav-btn" aria-label="步行約 ${walkMins} 分鐘，開啟 Apple 地圖步行導航">
                <span class="walk-nav-icon" aria-hidden="true">🚶</span>
                <span class="walk-nav-mins">步行 ${walkMins} 分</span>
                <span class="walk-nav-arrow" aria-hidden="true">↗</span>
              </a>`
            : `<a href="${appleMapsUrl}" target="_blank" rel="noopener" class="walk-nav-btn ${navMode}" aria-label="步行約 ${walkMins} 分鐘，開啟 Apple 地圖步行導航">
                <span class="walk-nav-icon" aria-hidden="true">🚶</span>
                <span class="walk-nav-text">
                  <span class="walk-nav-mins">步行 ${walkMins} 分</span>
                  <span class="walk-nav-sub">${navMode === "rescue" ? "追車導航" : "路線導航"} ↗</span>
                </span>
              </a>`
        }
        ${info.isToday && !isRescueParked ? `<span class="depart-badge">建議 ${formatHHmm(info.suggestedDeparture)} 出門</span>` : ""}
      </div>
    </div>

    <button id="openRecycleCardBtn" class="recycle-card" type="button"
      style="--card-tone:${tone.color};--card-bg:${tone.bg};--card-border:${tone.border};">
      <div class="recycle-card-top">
        <div class="recycle-icon-box">${tone.icon}</div>
        <div>
          <div class="recycle-kicker">${info.isToday ? "今日回收分類" : "下次收運預告"}</div>
          <div class="recycle-title">${escapeHtml(displaySummary.recycleTitle)}</div>
        </div>
        <span class="recycle-cta">物品速查 ▸</span>
      </div>
      <div class="recycle-sub">${escapeHtml(displaySummary.recycleSubtitle)}</div>
      ${displaySummary.extraNote ? `<div class="recycle-extra">${escapeHtml(displaySummary.extraNote)}</div>` : ""}
      ${
        displaySummary.isCollectionDay && !displaySummary.hasRecycling
          ? `<div style="font-size:12px;font-weight:700;color:var(--tone-general)">⚠️ 今日無資源回收車，請勿提回收物下樓</div>`
          : ""
      }
    </button>

    ${
      rescue || quickStops.length
        ? `
      <div style="margin-top:12px">
        <div style="font-size:12px;font-weight:600;color:var(--text-secondary);margin-bottom:6px">
          ${state.hasUpcomingToday ? "附近未過站・一鍵切換" : "附近最近 5 點（下次收運）"}
        </div>
        <div class="chip-row" style="padding:0">
          ${
            rescue
              ? `<button class="filter-chip" data-quick-stop="${escapeHtml(rescue.stop.id)}" type="button"
                  style="background:${stop.id === rescue.stop.id ? "var(--rescue-solid)" : "var(--rescue-soft)"};color:${stop.id === rescue.stop.id ? "#FFF" : "var(--rescue)"};border:1px solid ${stop.id === rescue.stop.id ? "transparent" : "var(--rescue-border)"};border-radius:12px;padding:8px 10px;text-align:left">
                  <div>⚡ ${rescue.isCurrentlyParked ? "停靠中" : `最快 ${escapeHtml(rescue.stop.a)}`} · 走${rescue.walkingMinutes}分</div>
                  <div style="font-size:11px;opacity:0.92;max-width:120px;overflow:hidden;text-overflow:ellipsis">${escapeHtml(rescue.stop.n)}</div>
                </button>`
              : ""
          }
          ${quickStops
            .map(
              (x) => `
            <button class="filter-chip ${stop.id === x.stop.id ? "active" : ""}" data-quick-stop="${escapeHtml(x.stop.id)}" type="button"
              style="border-radius:12px;padding:8px 10px;text-align:left">
              <div>${escapeHtml(x.stop.a)} · ${Math.round(x.meters)}m</div>
              <div style="font-size:11px;color:${stop.id === x.stop.id ? "rgba(255,255,255,0.92)" : "var(--text-secondary)"};max-width:110px;overflow:hidden;text-overflow:ellipsis">${escapeHtml(x.stop.n)}</div>
            </button>
          `
            )
            .join("")}
        </div>
      </div>
    `
        : ""
    }

    <div style="margin-top:12px;display:flex;flex-direction:column;gap:8px">
      <button id="reminderBtn" class="action-btn ${isReminding ? "reminding" : "secondary"}" type="button">
        ${isReminding ? "🔔 提前 10 分鐘提醒" : "🔔 開啟到站提醒"}
      </button>
    </div>
  `;

  document.getElementById("favToggleBtn")?.addEventListener("click", () => {
    if (state.favorites.has(stop.id)) state.favorites.delete(stop.id);
    else state.favorites.add(stop.id);
    saveState();
    renderVisibleStops();
    renderSheet();
  });

  document.getElementById("openRecycleCardBtn")?.addEventListener("click", openRecycleModal);
  document.getElementById("reminderBtn")?.addEventListener("click", () => toggleWebReminder(stop, info));

  sheetContent.querySelectorAll("[data-quick-stop]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const target = state.stops.find((s) => s.id === btn.dataset.quickStop);
      if (target) selectStop(target, true);
    });
  });
}

async function toggleWebReminder(stop, info) {
  if (state.reminderStopId === stop.id) {
    clearTimeout(state.reminderTimerId);
    state.reminderTimerId = null;
    state.reminderStopId = null;
    renderSheet();
    return;
  }

  if ("Notification" in window && Notification.permission === "default") {
    try {
      await Notification.requestPermission();
    } catch {}
  }

  const triggerMs = info.arrivalDate.getTime() - 10 * 60 * 1000 - Date.now();
  state.reminderStopId = stop.id;
  if (triggerMs > 0 && triggerMs < 12 * 3600 * 1000) {
    state.reminderTimerId = setTimeout(() => {
      const msg = `📍 ${stop.n} 10 分鐘後垃圾車到達！今日回收：${info.collectionSummary.recycleTitle}`;
      if ("Notification" in window && Notification.permission === "granted") {
        new Notification("倒垃圾提醒", { body: msg });
      } else {
        alert(msg);
      }
      state.reminderStopId = null;
      renderSheet();
    }, triggerMs);
  }
  renderSheet();
}

function setSheetState(next) {
  state.sheetState = next;
  bottomSheet.className = `bottom-sheet state-${next}`;
  renderSheet();
}

// Modals
function openModal(id) {
  document.getElementById(id)?.classList.remove("hidden");
}
function closeModal(id) {
  document.getElementById(id)?.classList.add("hidden");
}

function openRecycleModal() {
  state.recycleFilter = null;
  document.getElementById("recycleSearchInput").value = "";
  renderRecycleModal();
  openModal("recycleModal");
}

function renderRecycleModal() {
  const query = document.getElementById("recycleSearchInput").value.trim().toLowerCase();
  const chipsEl = document.getElementById("recycleFilterChips");
  const bodyEl = document.getElementById("recycleModalBody");

  const filterKeys = [null, "flat", "threeD", "other", "general", "foodWaste"];
  chipsEl.innerHTML = filterKeys
    .map((key) => {
      const label = key ? BUCKET_META[key].title : "全部";
      const active = state.recycleFilter === key ? "active" : "";
      return `<button class="filter-chip ${active}" data-bucket="${key || ""}" type="button">${label}</button>`;
    })
    .join("");

  chipsEl.querySelectorAll(".filter-chip").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.recycleFilter = btn.dataset.bucket || null;
      renderRecycleModal();
    });
  });

  let html = "";
  if (!query && !state.recycleFilter && state.selectedStop) {
    const info = computeNextArrival(
      state.selectedStop,
      new Date(),
      walkingMinutesFor(state.selectedStop),
      state.bufferMinutes,
      state.holidays,
      state.liveAlerts
    );
    const sum = info.isToday ? info.collectionSummary : info.tomorrowPreview || info.collectionSummary;
    const tone = TONE_STYLE[sum.tone] || TONE_STYLE.recycleAll;
    if (sum.recycleExamples?.length) {
      html += `
        <div class="list-card" style="background:${tone.bg};border:1px solid ${tone.border}">
          <div style="font-weight:800;color:${tone.color}">${tone.icon} ${info.isToday ? "今日" : "下次"}：${escapeHtml(sum.recycleTitle)}</div>
          ${sum.recycleExamples.map((e) => `<div class="tip-text">• ${escapeHtml(e)}</div>`).join("")}
        </div>
      `;
    }
  }

  const matched = state.recycleItems.filter((item) => {
    if (state.recycleFilter && item.bucket !== state.recycleFilter) return false;
    if (!query) return true;
    return (
      item.name.toLowerCase().includes(query) ||
      item.categoryLabel.toLowerCase().includes(query) ||
      item.tip.toLowerCase().includes(query) ||
      (item.keywords || []).some((k) => k.toLowerCase().includes(query))
    );
  });

  html += matched
    .map((item) => {
      const bm = BUCKET_META[item.bucket] || BUCKET_META.other;
      return `
        <div class="list-card">
          <div class="list-card-row">
            <strong style="font-size:14.5px">${escapeHtml(item.name)}</strong>
            <span class="badge-pill" style="background:${bm.bg};color:${bm.color}">${bm.title}</span>
          </div>
          <div class="tip-text">${escapeHtml(item.tip)}</div>
          ${state.city === "taipei" ? `<div style="font-size:11.5px;font-weight:600;color:${bm.color}">${bm.hint}</div>` : ""}
        </div>
      `;
    })
    .join("");

  bodyEl.innerHTML = html || `<div class="loading-state">找不到符合「${escapeHtml(query)}」的物品</div>`;
}

function renderSearchModal() {
  const q = document.getElementById("stopSearchInput").value.trim().toLowerCase();
  const bodyEl = document.getElementById("stopSearchBody");

  const favStops = !q ? state.stops.filter((s) => state.favorites.has(s.id)) : [];
  const filtered = (
    q
      ? state.stops.filter(
          (s) =>
            s.n.toLowerCase().includes(q) ||
            (s.d || "").toLowerCase().includes(q) ||
            (s.v || "").toLowerCase().includes(q)
        )
      : state.stops
  ).slice(0, 60);

  const renderRow = (s) => `
    <button class="alt-btn" data-stop-id="${escapeHtml(s.id)}" type="button">
      <div>
        <div class="alt-name">${escapeHtml(s.n)}</div>
        <div class="alt-sub">${escapeHtml([s.d, s.v].filter(Boolean).join(" "))}</div>
      </div>
      <strong style="color:var(--accent);font-variant-numeric:tabular-nums">${escapeHtml(s.a)}</strong>
    </button>
  `;

  let html = "";
  if (favStops.length) {
    html += `<div class="section-heading">我的收藏清運點</div>` + favStops.map(renderRow).join("");
  }
  html +=
    `<div class="section-heading" style="margin-top:${favStops.length ? 12 : 0}px">${CITIES[state.city].displayName}清運點（共 ${state.stops.length.toLocaleString()} 筆）</div>` +
    (filtered.length ? filtered.map(renderRow).join("") : `<div class="loading-state">查無相符清運點</div>`);

  bodyEl.innerHTML = html;
  bodyEl.querySelectorAll(".alt-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      const target = state.stops.find((s) => s.id === btn.dataset.stopId);
      if (target) {
        selectStop(target, true, true);
        closeModal("searchModal");
      }
    });
  });
}

function renderSettingsModal() {
  const body = document.getElementById("settingsBody");
  const stop = state.selectedStop;
  const weekRows = stop ? computeWeeklySchedule(stop, new Date()) : [];
  body.innerHTML = `
    ${
      stop
        ? `
      <div class="list-card">
        <strong style="font-size:15px">📅 一週清運與回收表（${escapeHtml(stop.n)}）</strong>
        <div class="week-list" style="margin-top:6px">
          ${weekRows
            .map((row) => {
              const rt = TONE_STYLE[row.summary.tone] || TONE_STYLE.restDay;
              return `
                <div class="week-row ${row.isToday ? "today" : ""}" style="background:var(--surface)">
                  <span class="week-day">${row.label}</span>
                  <span class="week-title" style="color:${row.summary.isCollectionDay ? rt.color : "var(--text-secondary)"}">
                    ${escapeHtml(row.summary.recycleTitle)}
                  </span>
                  <span class="week-time">${row.summary.isCollectionDay ? escapeHtml(stop.a) : "停收"}</span>
                </div>
              `;
            })
            .join("")}
        </div>
      </div>
    `
        : ""
    }

    <div class="list-card">
      <div class="list-card-row">
        <strong>出門保守緩衝時間</strong>
        <select id="bufferSelect" style="font-size:14px;padding:4px 8px;border-radius:8px;">
          ${[0, 2, 3, 5, 8, 10]
            .map(
              (m) =>
                `<option value="${m}" ${m === state.bufferMinutes ? "selected" : ""}>${
                  m === 0 ? "不額外緩衝" : `提早 ${m} 分鐘`
                }</option>`
            )
            .join("")}
        </select>
      </div>
      <div class="tip-text">系統會自動把「步行時間＋緩衝時間」扣掉算出最保險出門時刻。遇到春節或連假清運異動時，首頁會自動提前一週提醒。</div>
    </div>

    <div class="list-card" style="background:var(--accent-soft);border:1px solid var(--accent-border)">
      <strong style="font-size:14px;color:var(--accent)">📱 加到 iPhone 主畫面</strong>
      <div class="tip-text">
        用 iPhone <strong>Safari</strong> 點底部「分享」→「加入主畫面」，即可全螢幕使用。
      </div>
    </div>
  `;

  document.getElementById("bufferSelect")?.addEventListener("change", (e) => {
    state.bufferMinutes = Number(e.target.value);
    saveState();
    renderSheet();
  });
}

// Single-shot GPS locate (battery-safe)
function locateUserOnce(silent = false) {
  if (!navigator.geolocation) {
    if (!silent) alert("此瀏覽器不支援定位功能，請手動選擇縣市或搜尋地址。");
    return;
  }
  const btn = document.getElementById("locateBtn");
  btn.textContent = "…";
  navigator.geolocation.getCurrentPosition(
    async (pos) => {
      btn.textContent = "◎";
      const lat = pos.coords.latitude;
      const lng = pos.coords.longitude;
      state.userCoord = { lat, lng };

      if (userMarker) userMarker.remove();
      userMarker = L.circleMarker([lat, lng], {
        radius: 8,
        fillColor: "#007AFF",
        color: "#FFFFFF",
        weight: 3,
        fillOpacity: 1,
      }).addTo(map);

      const nearestCity = nearestCityCode(lat, lng);
      await loadCity(nearestCity, true);
    },
    (err) => {
      btn.textContent = "◎";
      if (!silent) {
        alert("無法取得定位，請確認 Safari 定位權限已開啟，或直接搜尋路名。");
      }
    },
    { enableHighAccuracy: false, timeout: 8000, maximumAge: 60000 }
  );
}

async function refreshLiveTrucks(force = false) {
  if (document.visibilityState === "hidden") return;
  const cityMeta = CITIES[state.city];
  if (!cityMeta?.supportsLiveGPS) {
    state.liveSnapshot = { liveSupported: false, trucks: [] };
    truckLayer.clearLayers();
    renderSheet();
    return;
  }
  if (!force && state.selectedStop) {
    const info = computeNextArrival(
      state.selectedStop,
      new Date(),
      walkingMinutesFor(state.selectedStop),
      state.bufferMinutes,
      state.holidays,
      state.liveAlerts
    );
    if (!info.isWithinActiveLiveWindow) return;
  }
  const data = await fetchJsonSafe(`${WORKER_BASE_URL}/live/${state.city}`, null);
  if (data) {
    state.liveSnapshot = data;
    renderLiveTrucks();
    renderSheet();
  }
}

// Event bindings
citySelect.addEventListener("change", (e) => loadCity(e.target.value, true));
document.getElementById("locateBtn").addEventListener("click", () => locateUserOnce(false));
document.getElementById("openSearchBtn").addEventListener("click", () => {
  document.getElementById("stopSearchInput").value = "";
  renderSearchModal();
  openModal("searchModal");
});
document.getElementById("openSettingsBtn").addEventListener("click", () => {
  renderSettingsModal();
  openModal("settingsModal");
});
document.getElementById("sheetHandleBtn").addEventListener("click", () => {
  const order = ["collapsed", "half", "expanded"];
  const next = order[(order.indexOf(state.sheetState) + 1) % order.length];
  setSheetState(next);
});
document.getElementById("recycleSearchInput").addEventListener("input", renderRecycleModal);
document.getElementById("stopSearchInput").addEventListener("input", renderSearchModal);

document.querySelectorAll("[data-close]").forEach((btn) => {
  btn.addEventListener("click", () => closeModal(btn.dataset.close));
});
document.querySelectorAll(".modal-backdrop").forEach((el) => {
  el.addEventListener("click", (e) => {
    if (e.target === el) el.classList.add("hidden");
  });
});

map.on("moveend zoomend", renderVisibleStops);

// Bootstrap
async function bootstrap() {
  if ("serviceWorker" in navigator) {
    navigator.serviceWorker.register("./sw.js").catch(() => {});
  }

  const [holidays, recycleItems, alertsPayload] = await Promise.all([
    fetchJsonSafe("./holidays.json", []),
    fetchJsonSafe("./recycle_items.json", []),
    fetchJsonSafe(`${WORKER_BASE_URL}/alerts`, { alerts: [] }),
  ]);

  state.holidays = holidays || [];
  state.recycleItems = recycleItems || [];
  state.liveAlerts = alertsPayload?.alerts || [];

  await loadCity(state.city, true);
  // Auto-locate on launch without requiring manual tap!
  locateUserOnce(true);

  // Foreground-only lightweight refresh every 30s (0% battery when tab hidden)
  setInterval(() => {
    if (document.visibilityState === "visible") {
      renderSheet();
      refreshLiveTrucks(false);
    }
  }, 30000);
}

bootstrap();
