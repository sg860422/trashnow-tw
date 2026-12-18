/**
 * TrashNow Cloudflare Worker (Free Tier: 100,000 req/day)
 *
 * Endpoints:
 *   GET /health           -> Service status
 *   GET /live/:city       -> Normalized real-time GPS trucks (30s Edge Cache)
 *   GET /alerts           -> NCDR typhoon work-stoppage + special announcements (10m Edge Cache)
 */

export interface Env {
  STATIC_BASE_URL: string;
  LIVE_CACHE_SECONDS: string;
  ALERTS_CACHE_SECONDS: string;
}

interface LiveTruck {
  lineId: string;
  car: string;
  lat: number;
  lng: number;
  location: string;
  reportedAt: string;
}

interface LiveResponse {
  city: string;
  liveSupported: boolean;
  fetchedAt: number;
  trucks: LiveTruck[];
  note?: string;
}

interface SpecialAlert {
  id: string;
  city: string; // "all" or CityCode
  severity: "warning" | "suspended" | "info";
  title: string;
  message: string;
  effectiveDate: string;
  sourceUrl: string;
}

const NTPC_LIVE_URL =
  "https://data.ntpc.gov.tw/api/datasets/39e17852-9ac9-45b7-bc60-d8d0ed7e3161/json?page=0&size=1000";

const NCDR_CAP_URL =
  "https://alerts.ncdr.nat.gov.tw/JSONAtomFeed.ashx?AlertType=33";

const CITY_NAME_TO_CODE: Record<string, string> = {
  臺北市: "taipei",
  台北市: "taipei",
  新北市: "newtaipei",
  桃園市: "taoyuan",
  臺中市: "taichung",
  台中市: "taichung",
  臺南市: "tainan",
  台南市: "tainan",
  高雄市: "kaohsiung",
};

function jsonResponse(body: unknown, maxAge: number, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": `public, max-age=${maxAge}`,
      "Access-Control-Allow-Origin": "*",
    },
  });
}

async function fetchNewTaipeiLive(): Promise<LiveTruck[]> {
  const resp = await fetch(NTPC_LIVE_URL, {
    headers: { "User-Agent": "TrashNow-Worker/1.0", Accept: "application/json" },
  });
  if (!resp.ok) {
    throw new Error(`NTPC upstream HTTP ${resp.status}`);
  }
  const rows = (await resp.json()) as Array<Record<string, string>>;
  const trucks: LiveTruck[] = [];
  for (const row of rows) {
    const lat = Number(row.latitude);
    const lng = Number(row.longitude);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat === 0 || lng === 0) {
      continue;
    }
    trucks.push({
      lineId: String(row.lineid ?? ""),
      car: String(row.car ?? ""),
      lat: Math.round(lat * 1e6) / 1e6,
      lng: Math.round(lng * 1e6) / 1e6,
      location: String(row.location ?? ""),
      reportedAt: String(row.time ?? ""),
    });
  }
  return trucks;
}

async function handleLiveCity(city: string, env: Env): Promise<Response> {
  const ttl = Number(env.LIVE_CACHE_SECONDS) || 30;
  const now = Math.floor(Date.now() / 1000);

  if (city === "taipei" || city === "taoyuan") {
    const body: LiveResponse = {
      city,
      liveSupported: false,
      fetchedAt: now,
      trucks: [],
      note: "此縣市環保局尚未公開無認證即時 GPS API，App 採用官方表定時刻預估。",
    };
    return jsonResponse(body, 300);
  }

  if (city === "newtaipei") {
    try {
      const trucks = await fetchNewTaipeiLive();
      const body: LiveResponse = {
        city,
        liveSupported: true,
        fetchedAt: now,
        trucks,
      };
      return jsonResponse(body, ttl);
    } catch (err) {
      const body: LiveResponse = {
        city,
        liveSupported: true,
        fetchedAt: now,
        trucks: [],
        note: `新北市即時 GPS 暫時無法連線：${String(err)}`,
      };
      return jsonResponse(body, 15, 200);
    }
  }

  if (city === "taichung" || city === "tainan" || city === "kaohsiung") {
    // Pluggable adapter slot: municipal live GPS feeds frequently rotate endpoints or require tokens.
    // Returns liveSupported=false gracefully until a verified public endpoint is configured.
    const body: LiveResponse = {
      city,
      liveSupported: false,
      fetchedAt: now,
      trucks: [],
      note: "官方表定時刻運作中；如需查看即時車機可一鍵開啟各市環保局頁面。",
    };
    return jsonResponse(body, 120);
  }

  return jsonResponse({ error: "Unsupported city code" }, 60, 400);
}

async function handleAlerts(env: Env): Promise<Response> {
  const ttl = Number(env.ALERTS_CACHE_SECONDS) || 600;
  const alerts: SpecialAlert[] = [];
  const today = new Date(Date.now() + 8 * 3600 * 1000).toISOString().slice(0, 10);

  // 1. Fetch official NCDR Typhoon / Natural Disaster Work-Stoppage Alerts
  try {
    const resp = await fetch(NCDR_CAP_URL, {
      headers: { "User-Agent": "TrashNow-Worker/1.0" },
    });
    if (resp.ok) {
      const feed = (await resp.json()) as {
        entry?: Array<{
          id?: string;
          title?: string;
          summary?: { "#text"?: string } | string;
          updated?: string;
        }>;
      };
      for (const entry of feed.entry ?? []) {
        const title = String(entry.title ?? "");
        const summary =
          typeof entry.summary === "string"
            ? entry.summary
            : String(entry.summary?.["#text"] ?? "");
        const combined = `${title} ${summary}`;
        if (!combined.includes("停止上班") && !combined.includes("停班")) {
          continue;
        }
        let matchedCity = "all";
        for (const [zhName, code] of Object.entries(CITY_NAME_TO_CODE)) {
          if (combined.includes(zhName)) {
            matchedCity = code;
            break;
          }
        }
        alerts.push({
          id: String(entry.id ?? `ncdr-${today}`),
          city: matchedCity,
          severity: "suspended",
          title: "天然災害停班停課警報",
          message: summary || title,
          effectiveDate: today,
          sourceUrl: "https://www.dgpa.gov.tw/",
        });
      }
    }
  } catch {
    // Non-fatal: continue with static announcements
  }

  // 2. Merge optional static special announcements from GitHub Pages
  if (env.STATIC_BASE_URL && !env.STATIC_BASE_URL.includes("YOUR_GITHUB_USER")) {
    try {
      const resp = await fetch(`${env.STATIC_BASE_URL}/special_announcements.json`);
      if (resp.ok) {
        const staticAlerts = (await resp.json()) as SpecialAlert[];
        alerts.push(...staticAlerts);
      }
    } catch {
      // Non-fatal
    }
  }

  return jsonResponse({ fetchedAt: Math.floor(Date.now() / 1000), alerts }, ttl);
}

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health") {
      return jsonResponse({ ok: true, service: "trashnow-live-proxy" }, 60);
    }

    const cache = caches.default;
    const cacheKey = new Request(url.toString(), request);
    const cached = await cache.match(cacheKey);
    if (cached) {
      return cached;
    }

    let response: Response;
    if (url.pathname.startsWith("/live/")) {
      const city = url.pathname.replace("/live/", "").toLowerCase().trim();
      response = await handleLiveCity(city, env);
    } else if (url.pathname === "/alerts") {
      response = await handleAlerts(env);
    } else {
      response = jsonResponse({ error: "Not found" }, 60, 404);
    }

    if (response.status === 200) {
      ctx.waitUntil(cache.put(cacheKey, response.clone()));
    }
    return response;
  },
};
