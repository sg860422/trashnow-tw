#!/usr/bin/env python3
"""
Build script: generates compressed per-city packs, holidays.json, recycle_items.json,
special_announcements.json, and manifest.json ready for GitHub Pages CDN deployment.
"""

from __future__ import annotations

import gzip
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

from fetch_holidays import fetch_holidays
from fetch_recycle_items import fetch_recycle_items
from fetch_six_cities import load_city_stops

ROOT = Path(__file__).resolve().parent
SEED_DIR = ROOT / "seed"
DIST_DIR = ROOT.parent / "dist"


def write_json_and_gz(path_no_gz: Path, payload: object) -> dict[str, object]:
    raw = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    gz_bytes = gzip.compress(raw, compresslevel=9)
    gz_path = path_no_gz.with_suffix(path_no_gz.suffix + ".gz")
    gz_path.parent.mkdir(parents=True, exist_ok=True)
    gz_path.write_bytes(gz_bytes)
    path_no_gz.write_bytes(raw)
    return {
        "sha256": hashlib.sha256(raw).hexdigest()[:16],
        "bytes": len(raw),
        "gzipBytes": len(gz_bytes),
    }


def main() -> None:
    sources = json.loads((ROOT / "sources.json").read_text(encoding="utf-8"))
    DIST_DIR.mkdir(parents=True, exist_ok=True)

    manifest_cities: dict[str, object] = {}
    for city, cfg in sources["cities"].items():
        stops = load_city_stops(city, cfg, SEED_DIR)
        meta = write_json_and_gz(DIST_DIR / "stops" / f"{city}.json", stops)
        manifest_cities[city] = {
            "displayName": cfg["displayName"],
            "liveSupported": bool(cfg.get("liveSupported", False)),
            "epaUrl": cfg["epaUrl"],
            "stopCount": len(stops),
            "packPath": f"stops/{city}.json.gz",
            "jsonPath": f"stops/{city}.json",
            **meta,
        }

    holidays = fetch_holidays(
        sources["holidays"]["cdnTemplate"],
        sources["holidays"]["years"],
        SEED_DIR / "holidays.json",
    )
    holidays_meta = write_json_and_gz(DIST_DIR / "holidays.json", holidays)

    recycle_items = fetch_recycle_items(
        sources["recycleItems"]["taipeiDatasetUrl"],
        SEED_DIR / "recycle_items.json",
    )
    recycle_meta = write_json_and_gz(DIST_DIR / "recycle_items.json", recycle_items)

    announcements_seed = SEED_DIR / "special_announcements.json"
    announcements = (
        json.loads(announcements_seed.read_text(encoding="utf-8"))
        if announcements_seed.exists()
        else []
    )
    (DIST_DIR / "special_announcements.json").write_text(
        json.dumps(announcements, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )

    manifest = {
        "schemaVersion": 1,
        "generatedAt": datetime.now(timezone.utc).isoformat(),
        "cities": manifest_cities,
        "holidays": {"path": "holidays.json", **holidays_meta},
        "recycleItems": {"path": "recycle_items.json", **recycle_meta},
        "announcementsPath": "special_announcements.json",
    }
    (DIST_DIR / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    print(f"Built packs into {DIST_DIR} ({len(manifest_cities)} cities)")


if __name__ == "__main__":
    main()
