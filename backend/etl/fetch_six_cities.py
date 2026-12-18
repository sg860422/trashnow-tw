#!/usr/bin/env python3
"""
Fetches and normalizes official Six-Municipality (六都) garbage truck stops.
Pure Python 3 stdlib — zero pip dependencies required.
"""

from __future__ import annotations

import json
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

from schema import (
    FRI,
    MON,
    MON_THU_MASK,
    SAT,
    STANDARD_FIVE_DAY_MASK,
    SUN,
    THU,
    TUE,
    TUE_FRI_MASK,
    WED,
    is_valid_taiwan_coord,
    make_stop,
    normalize_time,
    parse_float,
)

USER_AGENT = "TrashNow-OpenData-ETL/1.0 (+https://github.com/trashnow)"


def fetch_json(url: str, timeout: int = 30) -> Any:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def _ntpc_day_mask(row: dict[str, Any], prefix: str) -> int:
    mapping = [
        (f"{prefix}monday", MON),
        (f"{prefix}tuesday", TUE),
        (f"{prefix}wednesday", WED),
        (f"{prefix}thursday", THU),
        (f"{prefix}friday", FRI),
        (f"{prefix}saturday", SAT),
        (f"{prefix}sunday", SUN),
    ]
    mask = 0
    for key, bit in mapping:
        val = str(row.get(key, "")).strip().upper()
        if val in ("Y", "1", "TRUE", "是"):
            mask |= bit
    return mask


def fetch_taipei(url: str) -> list[dict[str, Any]]:
    """Fetch paginated records from data.taipei dataset 6bb3304b-4f46-4bb0-8cd1-60c66dcd1cae."""
    stops: list[dict[str, Any]] = []
    limit = 1000
    offset = 0
    while True:
        paged_url = f"{url}&limit={limit}&offset={offset}"
        payload = fetch_json(paged_url)
        if isinstance(payload, list):
            results = payload
        elif isinstance(payload, dict):
            result_obj = payload.get("result")
            if isinstance(result_obj, dict):
                results = result_obj.get("results", [])
            elif isinstance(result_obj, list):
                results = result_obj
            else:
                results = payload.get("results", [])
        else:
            results = []
        if not results:
            break
        for idx, row in enumerate(results):
            if not isinstance(row, dict):
                continue
            lat = parse_float(row.get("緯度"))
            lng = parse_float(row.get("經度"))
            arrival = normalize_time(row.get("抵達時間"))
            if not arrival or not is_valid_taiwan_coord(lat, lng):
                continue
            leave = normalize_time(row.get("離開時間"))
            district = str(row.get("行政區", ""))
            village = str(row.get("里別", ""))
            name = str(row.get("地點", "")) or f"{district}{village}清運點"
            line_id = str(row.get("路線", "") or row.get("車號", ""))
            stop_id = f"tpe-{row.get('_id', offset + idx)}"
            stops.append(
                make_stop(
                    stop_id=stop_id,
                    city="taipei",
                    district=district,
                    village=village,
                    name=name,
                    lat=lat,
                    lng=lng,
                    line_id=line_id,
                    arrival=arrival,
                    leave=leave,
                    garbage_days=STANDARD_FIVE_DAY_MASK,
                    recycle_days=STANDARD_FIVE_DAY_MASK,
                    food_waste_days=STANDARD_FIVE_DAY_MASK,
                    supports_live_gps=False,
                )
            )
        if len(results) < limit:
            break
        offset += limit
    return stops


def fetch_newtaipei(url: str) -> list[dict[str, Any]]:
    """Fetch paginated records from data.ntpc.gov.tw dataset edc3ad26-8ae7-4916-a00b-bc6048d19bf8."""
    stops: list[dict[str, Any]] = []
    page = 0
    size = 5000
    while page < 10:
        paged_url = f"{url}?page={page}&size={size}"
        rows = fetch_json(paged_url, timeout=45)
        if not isinstance(rows, list) or not rows:
            break
        for idx, row in enumerate(rows):
            lat = parse_float(row.get("latitude"))
            lng = parse_float(row.get("longitude"))
            arrival = normalize_time(row.get("time"))
            if not arrival or not is_valid_taiwan_coord(lat, lng):
                continue
            g_mask = _ntpc_day_mask(row, "garbage") or STANDARD_FIVE_DAY_MASK
            r_mask = _ntpc_day_mask(row, "recycling")
            f_mask = _ntpc_day_mask(row, "foodscraps")
            line_id = str(row.get("lineid", ""))
            rank = str(row.get("rank", idx))
            stops.append(
                make_stop(
                    stop_id=f"ntpc-{line_id}-{rank}-{page}",
                    city="newtaipei",
                    district=str(row.get("city", "")),
                    village=str(row.get("village", "")),
                    name=str(row.get("name", "")) or "新北市清運點",
                    lat=lat,
                    lng=lng,
                    line_id=line_id,
                    arrival=arrival,
                    garbage_days=g_mask,
                    recycle_days=r_mask,
                    food_waste_days=f_mask,
                    supports_live_gps=True,
                )
            )
        if len(rows) < size:
            break
        page += 1
    return stops


def fetch_generic_city(city: str, url: str, live_supported: bool) -> list[dict[str, Any]]:
    """
    Flexible adapter for Taoyuan, Taichung, Tainan, and Kaohsiung JSON Open Data.
    Handles common Chinese/English field names across Taiwan municipal Open Data portals.
    """
    payload = fetch_json(url, timeout=45)
    if isinstance(payload, list):
        rows = payload
    elif isinstance(payload, dict):
        rows = (
            payload.get("result", {}).get("records")
            or payload.get("result", {}).get("results")
            or payload.get("data")
            or payload.get("records")
            or []
        )
    else:
        rows = []

    stops: list[dict[str, Any]] = []
    for idx, row in enumerate(rows):
        if not isinstance(row, dict):
            continue
        lat = parse_float(row.get("lat") or row.get("latitude") or row.get("緯度") or row.get("Y") or row.get("Lat"))
        lng = parse_float(row.get("lng") or row.get("longitude") or row.get("經度") or row.get("X") or row.get("Lng"))
        arrival = normalize_time(
            row.get("time") or row.get("arrival") or row.get("清運時間") or row.get("抵達時間") or row.get("表定時間")
        )
        if not arrival or not is_valid_taiwan_coord(lat, lng):
            continue
        district = str(row.get("district") or row.get("行政區") or row.get("區別") or "")
        village = str(row.get("village") or row.get("里別") or "")
        name = str(row.get("name") or row.get("地點") or row.get("清運點") or row.get("清運地點") or row.get("地址") or f"{district}清運點")
        line_id = str(row.get("lineid") or row.get("路線") or row.get("車號") or f"{city}-{idx}")

        # Default recycle schedule hints for cities with route-based recycling days
        recycle_mask = STANDARD_FIVE_DAY_MASK
        if city in ("tainan", "kaohsiung", "taoyuan"):
            recycle_text = str(row.get("資源回收日") or row.get("回收日") or "")
            if "一" in recycle_text and "四" in recycle_text:
                recycle_mask = MON_THU_MASK
            elif "二" in recycle_text and "五" in recycle_text:
                recycle_mask = TUE_FRI_MASK

        stops.append(
            make_stop(
                stop_id=f"{city}-{idx}",
                city=city,
                district=district,
                village=village,
                name=name,
                lat=lat,
                lng=lng,
                line_id=line_id,
                arrival=arrival,
                garbage_days=STANDARD_FIVE_DAY_MASK,
                recycle_days=recycle_mask,
                food_waste_days=STANDARD_FIVE_DAY_MASK,
                supports_live_gps=live_supported,
            )
        )
    return stops


def load_city_stops(city: str, cfg: dict[str, Any], seed_dir: Path) -> list[dict[str, Any]]:
    """Fetch live Open Data for `city`; fall back to seed file if the government portal is unreachable."""
    fmt = cfg.get("format", "generic_json")
    url = cfg["datasetUrl"]
    try:
        if fmt == "taipei_api":
            stops = fetch_taipei(url)
        elif fmt == "ntpc_json":
            stops = fetch_newtaipei(url)
        else:
            stops = fetch_generic_city(city, url, bool(cfg.get("liveSupported", False)))
        if stops:
            print(f"[OK] {city}: fetched {len(stops)} stops from official Open Data", file=sys.stderr)
            return stops
    except Exception as exc:
        print(f"[WARN] {city}: live fetch failed ({exc}), falling back to seed dataset", file=sys.stderr)

    seed_file = seed_dir / f"{city}.json"
    if seed_file.exists():
        data = json.loads(seed_file.read_text(encoding="utf-8"))
        print(f"[SEED] {city}: loaded {len(data)} seed stops", file=sys.stderr)
        return data
    return []
