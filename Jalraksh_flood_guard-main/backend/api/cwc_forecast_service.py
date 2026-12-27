"""Retrieve and structure the CWC public advisory flood forecast table.

This is a station-level feed. Risk categories are passed through from CWC; no
local ML score or synthetic station value is generated here.
"""
from __future__ import annotations

from html.parser import HTMLParser
import re
import time
from typing import Any

import requests

CWC_TABLE_URL = "https://aff.india-water.gov.in/table.php"
_CACHE_SECONDS = 300.0
_CACHE: tuple[float, dict[str, Any]] | None = None


class _CwcTableParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.rows: list[list[str]] = []
        self._row: list[str] | None = None
        self._cell: list[str] | None = None

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        name = tag.lower()
        if name == "tr":
            self._row = []
        elif name in ("td", "th") and self._row is not None:
            self._cell = []

    def handle_data(self, data: str) -> None:
        if self._cell is not None:
            self._cell.append(data)

    def handle_endtag(self, tag: str) -> None:
        name = tag.lower()
        if name in ("td", "th") and self._cell is not None:
            self._row.append(" ".join(" ".join(self._cell).split()))
            self._cell = None
        elif name == "tr" and self._row is not None:
            if self._row:
                self.rows.append(self._row)
            self._row = None


def _key(value: str | None) -> str:
    return re.sub(r"[^a-z0-9]", "", (value or "").casefold())


def _station_record(cells: list[str]) -> dict[str, Any] | None:
    # CWC table columns: serial, site, river, district, state, WL;DL;HFL,
    # short-range triplet, then seven forecast triplets (time, condition, WL).
    if len(cells) < 9 or not cells[0].strip().isdigit():
        return None
    threshold_text = cells[5]
    threshold_parts = threshold_text.split(";", 1)
    warning_level = threshold_parts[0].strip() if threshold_parts else ""
    danger_and_hfl = threshold_parts[1].split(":", 1) if len(threshold_parts) > 1 else []
    danger_level = danger_and_hfl[0].strip() if danger_and_hfl else ""
    highest_flood_level = danger_and_hfl[1].strip() if len(danger_and_hfl) > 1 else ""

    short = {
        "time": cells[6] if len(cells) > 6 else "",
        "condition": cells[7] if len(cells) > 7 else "",
        "water_level_m": cells[8] if len(cells) > 8 else "",
    }
    days = []
    for day in range(1, 8):
        offset = 9 + (day - 1) * 3
        if offset >= len(cells):
            break
        days.append({
            "day": day,
            "time": cells[offset] if len(cells) > offset else "",
            "condition": cells[offset + 1] if len(cells) > offset + 1 else "",
            "max_water_level_m": cells[offset + 2] if len(cells) > offset + 2 else "",
        })

    condition_rank = {"normal": 0, "above normal": 1, "severe": 2, "extreme": 3}
    condition_candidates = [
        {"day": 0, "time": short["time"], "condition": short["condition"]},
        *[{"day": day["day"], "time": day["time"], "condition": day["condition"]} for day in days],
    ]
    ranked_conditions = [
        item for item in condition_candidates
        if item["condition"].strip().casefold() in condition_rank
    ]
    peak = max(
        ranked_conditions,
        key=lambda item: condition_rank[item["condition"].strip().casefold()],
        default={"day": None, "time": "", "condition": "Unavailable"},
    )

    return {
        "station": cells[1].strip(),
        "river": cells[2].strip(),
        "district": cells[3].strip(),
        "state": cells[4].strip(),
        "warning_level_m": warning_level,
        "danger_level_m": danger_level,
        "highest_flood_level_m": highest_flood_level,
        "short_range": short,
        "forecast_days": days,
        "current_condition": short["condition"] or "Unavailable",
        "risk_category": peak["condition"],
        "peak_forecast": peak,
    }


def fetch_cwc_station_forecasts(*, state: str = "", district: str = "") -> dict[str, Any]:
    """Retrieve current CWC station forecasts and filter by exact region names."""
    global _CACHE
    now = time.monotonic()
    if _CACHE is not None and now - _CACHE[0] < _CACHE_SECONDS:
        payload = _CACHE[1]
    else:
        response = requests.get(
            CWC_TABLE_URL,
            headers={"User-Agent": "Jalkawach/1.0 (CWC public forecast reader)"},
            timeout=20,
        )
        response.raise_for_status()
        page = response.text
        parser = _CwcTableParser()
        parser.feed(page)
        records = [record for row in parser.rows if (record := _station_record(row))]
        if not records:
            raise ValueError("CWC forecast page did not contain a readable station table.")
        run_match = re.search(r"Last model run\s*:\s*([^<\r\n]+)", page, flags=re.IGNORECASE)
        payload = {
            "available": True,
            "source": "Central Water Commission (CWC) Advisory Flood Forecast",
            "source_url": CWC_TABLE_URL,
            "model_run_time": " ".join(run_match.group(1).split()) if run_match else None,
            "stations": records,
        }
        _CACHE = (now, payload)

    state_key = _key(state)
    district_key = _key(district)
    matched = [
        row for row in payload["stations"]
        if (not state_key or _key(row["state"]) == state_key)
        and (not district_key or _key(row["district"]) == district_key)
    ]
    # RAG retrieval context: retain source station rows verbatim in structured
    # form and generate a deterministic summary from only the retrieved rows.
    if matched:
        summary = "; ".join(
            f"{row['station']} on {row['river']}: {row['risk_category']}"
            for row in matched[:8]
        )
    else:
        summary = "CWC has no matching forecast station for this exact state/district query."
    return {
        "available": True,
        "source": payload["source"],
        "source_url": payload["source_url"],
        "model_run_time": payload["model_run_time"],
        "retrieval_method": "Exact state/district retrieval from CWC station table; deterministic source-grounded summary",
        "retrieval_query": {"state": state, "district": district},
        "retrieved_count": len(matched),
        "summary": summary,
        "retrieved_context": [
            {
                "station": row["station"],
                "river": row["river"],
                "district": row["district"],
                "state": row["state"],
                "risk_category": row["risk_category"],
                "short_range": row["short_range"],
                "forecast_days": row["forecast_days"],
                "thresholds_m": {
                    "warning": row["warning_level_m"],
                    "danger": row["danger_level_m"],
                    "highest_flood": row["highest_flood_level_m"],
                },
            }
            for row in matched
        ],
        "stations": matched,
    }
