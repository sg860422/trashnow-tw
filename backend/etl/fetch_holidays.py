#!/usr/bin/env python3
"""
Fetches Taiwan national holiday calendar (ruyut/TaiwanCalendar) and enriches it
with Lunar New Year / National Holiday garbage collection hints.
"""

from __future__ import annotations

import json
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

USER_AGENT = "TrashNow-OpenData-ETL/1.0"

LUNAR_NEW_YEAR_HINTS = {
    "農曆除夕": ("adjusted", "除夕各縣市多改為白天提前清運，夜間停收，請依環保局公告為準"),
    "春節": ("suspended", "春節初一至初三多數縣市停收垃圾與回收，初四起陸續恢復清運"),
    "初一": ("suspended", "春節初一各縣市停收垃圾與資源回收"),
    "初二": ("suspended", "春節初二各縣市停收垃圾與資源回收"),
    "初三": ("suspended", "春節初三各縣市停收垃圾與資源回收"),
}


def fetch_holidays(cdn_template: str, years: list[int], fallback_path: Path) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    for year in years:
        url = cdn_template.format(year=year)
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw_days = json.loads(resp.read().decode("utf-8"))
            for item in raw_days:
                desc = str(item.get("description", "")).strip()
                if not desc:
                    continue
                date_raw = str(item.get("date", ""))
                if len(date_raw) != 8:
                    continue
                iso_date = f"{date_raw[0:4]}-{date_raw[4:6]}-{date_raw[6:8]}"
                status = "notice"
                advice = f"適逢{desc}，部分清運點時間可能調整，建議提前 5 分鐘確認。"
                for key, (st, msg) in LUNAR_NEW_YEAR_HINTS.items():
                    if key in desc:
                        status = st
                        advice = msg
                        break
                records.append(
                    {
                        "date": iso_date,
                        "name": desc,
                        "isHoliday": bool(item.get("isHoliday", False)),
                        "collectionStatus": status,
                        "advice": advice,
                    }
                )
        except (urllib.error.URLError, TimeoutError, ValueError) as exc:
            print(f"[WARN] holidays {year}: fetch failed ({exc})", file=sys.stderr)

    if records:
        return records
    if fallback_path.exists():
        return json.loads(fallback_path.read_text(encoding="utf-8"))
    return []
