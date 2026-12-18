#!/usr/bin/env python3
"""
Fetches and normalizes Taipei City Recycling Classification dataset (dataset/15923)
into a compact offline dictionary (< 50 KB) for instant item lookup.
"""

from __future__ import annotations

import json
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

USER_AGENT = "TrashNow-OpenData-ETL/1.0"


def infer_bucket(category: str, schedule_text: str) -> str:
    combined = f"{category} {schedule_text}"
    if "平面" in combined or "紙類" in combined or "舊衣" in combined or "塑膠袋" in combined:
        return "flat"
    if "立體" in combined or "瓶罐" in combined or "容器" in combined or "家電" in combined or "3C" in combined:
        return "threeD"
    if "一般垃圾" in combined or "不可回收" in combined:
        return "general"
    if "廚餘" in combined:
        return "foodWaste"
    return "other"


def fetch_recycle_items(url: str, fallback_path: Path) -> list[dict[str, Any]]:
    items: list[dict[str, Any]] = []
    try:
        offset = 0
        limit = 500
        while True:
            req = urllib.request.Request(
                f"{url}&limit={limit}&offset={offset}",
                headers={"User-Agent": USER_AGENT},
            )
            with urllib.request.urlopen(req, timeout=25) as resp:
                payload = json.loads(resp.read().decode("utf-8", errors="replace"))
            if isinstance(payload, list):
                rows = payload
            elif isinstance(payload, dict):
                res = payload.get("result")
                if isinstance(res, dict):
                    rows = res.get("results", [])
                elif isinstance(res, list):
                    rows = res
                else:
                    rows = payload.get("results", [])
            else:
                rows = []
            if not rows:
                break
            for idx, row in enumerate(rows):
                if not isinstance(row, dict):
                    continue
                name = str(row.get("品項") or row.get("名稱") or row.get("子類別") or "").strip()
                category = str(row.get("大類別") or row.get("分類") or "").strip()
                tip = str(row.get("說明") or row.get("備註") or "").strip()
                schedule_text = str(row.get("回收時間") or "").strip()
                if not name:
                    continue
                items.append(
                    {
                        "id": f"item-{offset + idx}",
                        "name": name,
                        "keywords": [name],
                        "bucket": infer_bucket(category, schedule_text),
                        "categoryLabel": category or "資源回收",
                        "tip": tip or "請清理乾淨後交由資源回收車回收。",
                    }
                )
            if len(rows) < limit:
                break
            offset += limit
    except Exception as exc:
        print(f"[WARN] recycle items fetch failed ({exc}), using fallback dictionary", file=sys.stderr)

    if items:
        return items
    if fallback_path.exists():
        return json.loads(fallback_path.read_text(encoding="utf-8"))
    return []
