"""Audit public Indian hydrological/disaster sources for verified non-flood observations (2015-2023).

Rules enforced:
- Never assume missing flood records mean no flood occurred.
- Never classify below-warning river levels as proof of no urban flooding.
- Never fabricate data or generate artificial labels.
"""
from __future__ import annotations

from pathlib import Path

import pandas as pd
import requests

BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
PROCESSED_CSV = DATA_DIR / "processed_flood_data.csv"
OUTPUT_CSV = DATA_DIR / "non_flood_observations.csv"
REPORT_PATH = BASE_DIR / "non_flood_data_report.txt"

CSV_COLUMNS = [
    "date",
    "district",
    "state",
    "river_water_level_m",
    "warning_level_m",
    "flood_status",
    "observation_coverage",
    "source_reference",
    "notes",
]


def probe_endpoint(url: str, timeout: int = 8) -> str:
    try:
        resp = requests.get(url, timeout=timeout, headers={"User-Agent": "FloodGuardAI-ML/1.0"})
        return f"HTTP {resp.status_code} ({resp.headers.get('content-type', 'unknown')})"
    except Exception as exc:
        return f"Unavailable ({type(exc).__name__})"


def main() -> None:
    processed = pd.read_csv(PROCESSED_CSV, usecols=["district", "state"])
    districts_44 = processed.drop_duplicates().sort_values(["state", "district"]).reset_index(drop=True)

    # Probe live public endpoints
    cwc_root = probe_endpoint("https://ffs.india-water.gov.in/")
    cwc_api = probe_endpoint("https://ffs.india-water.gov.in/iam/api/layer-data/stations")
    nwic_status = probe_endpoint("https://nwdp.nwic.gov.in/")
    wris_status = probe_endpoint("https://indiawris.gov.in/")
    ndma_status = probe_endpoint("https://sachet.ndma.gov.in/cap_public_website/FetchAllAlertDetails")
    bhuvan_status = probe_endpoint("https://bhuvan.nrsc.gov.in/")

    # Check NDMA Sachet payload coverage (live alerts only, no 2015-2023 archive)
    ndma_live_count = 0
    try:
        r = requests.get(
            "https://sachet.ndma.gov.in/cap_public_website/FetchAllAlertDetails",
            timeout=8,
            headers={"User-Agent": "FloodGuardAI-ML/1.0"},
        )
        if r.ok and isinstance(r.json(), list):
            ndma_live_count = len(r.json())
    except Exception:
        pass

    # Save empty schema-compliant CSV (0 fabricated rows)
    out_df = pd.DataFrame(columns=CSV_COLUMNS)
    out_df.to_csv(OUTPUT_CSV, index=False)

    report_lines = [
        "========================================================================",
        "FLOODGUARD AI - VERIFIED NON-FLOOD OBSERVATIONS AUDIT & COLLECTION REPORT",
        "========================================================================",
        "",
        f"Target districts from processed_flood_data.csv: {len(districts_44)} districts (2015-2023)",
        f"Output CSV: {OUTPUT_CSV}",
        f"Records collected: {len(out_df)} (0 fabricated records)",
        "Districts covered with verified 2015-2023 non-flood labels: 0 / 44",
        "Date range collected: None (no public 2015-2023 verified non-flood archive accessible)",
        "",
        "------------------------------------------------------------------------",
        "1. INVESTIGATION OF INDIAN DATA SOURCES",
        "------------------------------------------------------------------------",
        "",
        "A. Central Water Commission (CWC - ffs.india-water.gov.in)",
        f"   - Endpoint probe: root -> {cwc_root}; station API -> {cwc_api}",
        "   - Fields provided (when accessible): Station name, River, River water level, Warning/Danger level, Date/Time.",
        "   - Missing fields: District-wide flood status, urban/pluvial flood status, continuous 2015-2023 public bulk archive.",
        "   - Access: Operational web portal (no public unauthenticated 2015-2023 bulk CSV API).",
        "   - Limitation: Below-warning river levels at a gauge do NOT prove absence of urban/pluvial flooding.",
        "",
        "B. India-WRIS & National Water Data Portal (indiawris.gov.in / nwdp.nwic.gov.in)",
        f"   - Endpoint probe: India-WRIS -> {wris_status}; NWIC -> {nwic_status}",
        "   - Fields provided: Hydrological station metadata, river water level, discharge, date.",
        "   - Missing fields: Verified flood/no-flood ground-truth status, urban inundation status.",
        "   - Access: Portal UI / GODL downloads (often requires interactive portal filtering, API registration, or SSL/network stability).",
        "   - Limitation: Gauge water level alone does not rule out localized or urban flooding.",
        "",
        "C. National Disaster Management Authority (NDMA Sachet - sachet.ndma.gov.in)",
        f"   - Endpoint probe: {ndma_status} (returned {ndma_live_count} currently active alerts)",
        "   - Fields provided: Alert severity, disaster_type, area_description, effective_start_time, effective_end_time, alert_source.",
        "   - Missing fields: Historical 2015-2023 archive, river/warning levels, verified 'no-flood' confirmations.",
        "   - Access: Publicly readable JSON for active alerts only.",
        "   - Limitation: Absence of an alert cannot be assumed to mean no flood occurred.",
        "",
        "D. State Disaster Management Authorities (SDMA - e.g. ASDMA, KSDMA, BSDMA)",
        "   - Fields provided: Daily monsoon situation reports (PDF/HTML bulletins) with district flood impact.",
        "   - Missing fields: Standardized machine-readable CSV/API across states, continuous off-season 'nil' verification, river warning levels.",
        "   - Access: Scattered state portals; mostly daily PDFs without unified historical APIs.",
        "",
        "E. District Disaster Management Authorities (DDMA)",
        "   - Fields provided: Local district control-room daily situation reports / nil reports (when published).",
        "   - Missing fields: Standardized public digital archives across all 44 districts for 2015-2023.",
        "   - Access: Mostly internal administrative records or ad-hoc district website PDFs; requires official permission/RTI.",
        "",
        "F. ISRO / NRSC Bhuvan & NDEM (bhuvan.nrsc.gov.in)",
        f"   - Endpoint probe: {bhuvan_status}",
        "   - Fields provided: Satellite-derived flood inundation polygons/rasters for major flood events, state/district hazard layers.",
        "   - Missing fields: Continuous daily 2015-2023 verified '0% inundation / no-flood' ground-truth table across all 44 districts.",
        "   - Access: Interactive Bhuvan Disaster Services; bulk/archive downloads require Bhuvan/NRSC user registration or authorization (and cloud cover affects optical sensors).",
        "",
        "------------------------------------------------------------------------",
        "2. CAN RELIABLE NON-FLOOD LABELS BE CREATED RIGHT NOW?",
        "------------------------------------------------------------------------",
        "CONCLUSION: NO.",
        "Reliable verified non-flood (0) labels cannot be created from currently accessible public APIs",
        "without violating scientific integrity (assuming missing records = no flood, or treating",
        "below-warning river levels as proof of no urban flooding).",
        "",
        "------------------------------------------------------------------------",
        "3. EXACTLY WHAT IS MISSING",
        "------------------------------------------------------------------------",
        "To construct verified non-flood (0) labels for the 44 districts (2015-2023), we need:",
        "  1. Continuous SAR-based (e.g. Sentinel-1) or fused satellite flood-extent time series",
        "     confirming 0% surface water anomaly / inundation across each district boundary on observed dates.",
        "  2. Official DDMA/SDMA daily 'nil-flood' situation logs covering both monsoon and non-monsoon days",
        "     for all 44 districts (2015-2023).",
        "  3. District-level urban/pluvial drainage & inundation logs (distinct from river gauge levels).",
    ]

    REPORT_PATH.write_text("\n".join(report_lines), encoding="utf-8")
    print(f"Saved empty schema CSV to {OUTPUT_CSV} (0 fabricated records)")
    print(f"Saved report to {REPORT_PATH}")


if __name__ == "__main__":
    main()
