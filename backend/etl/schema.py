#!/usr/bin/env python3
"""
Unified schema helpers and bitmask utilities for TrashNow Taiwan 6-City Open Data ETL.

Weekday bitmask convention (matches Swift `WeekdayMask` OptionSet):
  bit 0 (1)  = Monday
  bit 1 (2)  = Tuesday
  bit 2 (4)  = Wednesday
  bit 3 (8)  = Thursday
  bit 4 (16) = Friday
  bit 5 (32) = Saturday
  bit 6 (64) = Sunday

Standard Taiwan 5-day schedule (Mon, Tue, Thu, Fri, Sat) = 1|2|8|16|32 = 59.
"""

from __future__ import annotations

import re
from typing import Any

MON = 1 << 0
TUE = 1 << 1
WED = 1 << 2
THU = 1 << 3
FRI = 1 << 4
SAT = 1 << 5
SUN = 1 << 6

STANDARD_FIVE_DAY_MASK = MON | TUE | THU | FRI | SAT  # 59
MON_THU_MASK = MON | THU                              # 9
TUE_FRI_MASK = TUE | FRI                              # 18
ALL_DAYS_MASK = MON | TUE | WED | THU | FRI | SAT | SUN  # 127

TIME_RE = re.compile(r"(\d{1,2}):?(\d{2})")


def normalize_time(raw: Any) -> str | None:
    """Normalize '1930', '19:30', '19:30:00' -> '19:30'."""
    if raw is None:
        return None
    text = str(raw).strip()
    if not text:
        return None
    m = TIME_RE.search(text)
    if not m:
        return None
    hour = int(m.group(1))
    minute = int(m.group(2))
    if 0 <= hour <= 23 and 0 <= minute <= 59:
        return f"{hour:02d}:{minute:02d}"
    return None


def parse_float(raw: Any) -> float | None:
    if raw is None:
        return None
    try:
        val = float(str(raw).strip())
        if val == 0.0:
            return None
        return round(val, 6)
    except ValueError:
        return None


def is_valid_taiwan_coord(lat: float | None, lng: float | None) -> bool:
    if lat is None or lng is None:
        return False
    return 21.5 <= lat <= 25.5 and 119.5 <= lng <= 122.5


def make_stop(
    *,
    stop_id: str,
    city: str,
    district: str,
    village: str,
    name: str,
    lat: float,
    lng: float,
    line_id: str,
    arrival: str,
    leave: str | None = None,
    garbage_days: int = STANDARD_FIVE_DAY_MASK,
    recycle_days: int = STANDARD_FIVE_DAY_MASK,
    food_waste_days: int = STANDARD_FIVE_DAY_MASK,
    supports_live_gps: bool = False,
) -> dict[str, Any]:
    """Produce a compact dictionary matching Swift `TrashStop` CodingKeys."""
    record: dict[str, Any] = {
        "id": stop_id,
        "c": city,
        "d": district.strip(),
        "v": village.strip(),
        "n": name.strip(),
        "la": round(lat, 6),
        "lo": round(lng, 6),
        "l": line_id.strip(),
        "a": arrival,
        "gd": garbage_days,
        "rd": recycle_days,
        "fd": food_waste_days,
    }
    if leave and leave != arrival:
        record["lv"] = leave
    if supports_live_gps:
        record["gps"] = True
    return record
