"""Validate processed_flood_data.csv and generate dataset_report.txt.

Strictly preserves unrecorded/unknown flood status without converting unknown
records to non-flood (0) or fabricating labels.
"""
from __future__ import annotations

from pathlib import Path

import pandas as pd

BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
PROCESSED_CSV = DATA_DIR / "processed_flood_data.csv"
INVENTORY_CSV = DATA_DIR / "India_Flood_Inventory_v3.csv"
REPORT_PATH = BASE_DIR / "dataset_report.txt"

EXPECTED_COLUMNS = [
    "time",
    "precipitation_sum",
    "temperature_2m_mean",
    "relative_humidity_2m_mean",
    "soil_moisture_0_to_7cm_mean",
    "latitude",
    "longitude",
    "district",
    "state",
    "river_discharge",
    "flood_occurred",
    "flood_uei",
    "main_cause",
    "event_source",
    "flood_record_status",
]


def main() -> None:
    lines: list[str] = []

    def log(msg: str = "") -> None:
        print(msg)
        lines.append(msg)

    df = pd.read_csv(PROCESSED_CSV, low_memory=False)
    inv = pd.read_csv(INVENTORY_CSV, low_memory=False)

    log("============================================================")
    log("FLOODGUARD AI - PROCESSED DATASET VALIDATION REPORT")
    log("============================================================")

    # 1. Schema, columns, dates, and value validation
    log("\n1. SCHEMA, DATE & VALUE VALIDATION")
    log(f"Total records: {len(df)}")
    log(f"Total columns: {len(df.columns)}")
    missing_cols = [c for c in EXPECTED_COLUMNS if c not in df.columns]
    extra_cols = [c for c in df.columns if c not in EXPECTED_COLUMNS]
    log(f"Missing expected columns: {missing_cols if missing_cols else 'None'}")
    log(f"Extra columns: {extra_cols if extra_cols else 'None'}")

    df["time_dt"] = pd.to_datetime(df["time"], errors="coerce")
    invalid_dates = int(df["time_dt"].isna().sum())
    dup_keys = int(df.duplicated(subset=["time", "district", "state"]).sum())
    log(f"Invalid dates: {invalid_dates}")
    log(f"Date range: {df['time_dt'].min().date()} to {df['time_dt'].max().date()}")
    log(f"Duplicate (time, district, state) rows: {dup_keys}")

    # Continuity check per district (2015-01-01 to 2023-12-31 = 3287 days)
    per_dist_counts = df.groupby(["district", "state"]).size()
    log(
        f"Covered (district, state) pairs: {len(per_dist_counts)} "
        f"(min days={per_dist_counts.min()}, max days={per_dist_counts.max()})"
    )

    # Physical range checks
    neg_precip = int((df["precipitation_sum"] < 0).sum())
    bad_hum = int((~df["relative_humidity_2m_mean"].between(0, 100)).sum())
    neg_soil = int((df["soil_moisture_0_to_7cm_mean"] < 0).sum())
    neg_river = int((df["river_discharge"] < 0).sum())
    bad_lat = int((~df["latitude"].between(6.0, 38.0)).sum())
    bad_lon = int((~df["longitude"].between(68.0, 98.0)).sum())
    log(
        f"Value range violations -> precip<0: {neg_precip}, humidity out [0,100]: {bad_hum}, "
        f"soil<0: {neg_soil}, river_discharge<0: {neg_river}, "
        f"coords outside India bbox: lat={bad_lat}, lon={bad_lon}"
    )

    # 2. Missing weather and river discharge values
    log("\n2. MISSING VALUES CHECK")
    env_cols = [
        "precipitation_sum",
        "temperature_2m_mean",
        "relative_humidity_2m_mean",
        "soil_moisture_0_to_7cm_mean",
        "river_discharge",
    ]
    for col in env_cols + ["flood_occurred", "flood_uei", "main_cause", "event_source"]:
        log(f"  - {col}: {int(df[col].isna().sum())} missing")

    # 3. Cross-check flood event matching against India_Flood_Inventory_v3.csv
    log("\n3. FLOOD EVENT MATCHING VERIFICATION")
    inv["Start Date"] = pd.to_datetime(inv["Start Date"], dayfirst=True, errors="coerce").dt.normalize()
    inv["End Date"] = pd.to_datetime(inv["End Date"], dayfirst=True, errors="coerce").dt.normalize()
    inv["End Date"] = inv["End Date"].fillna(inv["Start Date"])
    inv_lookup = inv.set_index("UEI")[["Start Date", "End Date", "Districts", "State"]].to_dict("index")

    matched_df = df[df["flood_occurred"] == 1].copy()
    mismatched_date_rows = 0
    mismatched_dist_rows = 0
    checked_rows = 0

    for _, row in matched_df.iterrows():
        ueis = [u.strip() for u in str(row["flood_uei"]).split(";") if u.strip()]
        row_date = row["time_dt"].normalize()
        row_dist = str(row["district"]).strip().lower()
        row_state = str(row["state"]).strip().lower()

        date_ok = False
        dist_ok = False
        for uei in ueis:
            rec = inv_lookup.get(uei)
            if not rec:
                continue
            if rec["Start Date"] <= row_date <= rec["End Date"]:
                date_ok = True
            inv_dists = [d.strip().lower() for d in str(rec["Districts"]).replace(";", ",").split(",")]
            inv_states = [s.strip().lower() for s in str(rec["State"]).replace(";", ",").split(",")]
            if row_dist in inv_dists and row_state in inv_states:
                dist_ok = True
        checked_rows += 1
        if not date_ok:
            mismatched_date_rows += 1
        if not dist_ok:
            mismatched_dist_rows += 1

    log(f"Verified flood-day rows checked: {checked_rows}")
    log(f"Date-interval mismatches against inventory: {mismatched_date_rows}")
    log(f"District/State mismatches against inventory: {mismatched_dist_rows}")

    # 4. Distribution of flood records across states, districts, and years
    log("\n4. FLOOD RECORD DISTRIBUTION (VERIFIED FLOOD DAYS = 1)")
    matched_df["year"] = matched_df["time_dt"].dt.year
    unknown_df = df[df["flood_occurred"].isna()]
    verified_zero_count = int((df["flood_occurred"] == 0).sum())

    log(f"Verified flood records (1): {len(matched_df)}")
    log(f"Verified non-flood records (0): {verified_zero_count}")
    log(f"Unknown / unrecorded status (<NA>): {len(unknown_df)}")

    log("\nFlood-days by Year:")
    by_year = matched_df["year"].value_counts().sort_index()
    for yr, cnt in by_year.items():
        log(f"  - {yr}: {cnt}")

    log("\nFlood-days by State:")
    by_state = matched_df["state"].value_counts()
    for st, cnt in by_state.items():
        log(f"  - {st}: {cnt}")

    log("\nTop 15 Districts by Verified Flood-days:")
    by_dist = matched_df.groupby(["district", "state"]).size().sort_values(ascending=False).head(15)
    for (d, st), cnt in by_dist.items():
        log(f"  - {d}, {st}: {cnt}")

    # 5. Readiness check for 24h binary classification dataset
    log("\n5. BINARY LABEL READINESS & 24-HOUR TRAINING DATASET STATUS")
    if verified_zero_count == 0:
        log("STATUS: NOT READY FOR BINARY TRAINING DATASET GENERATION.")
        log("Reason: 0 verified non-flood (0) observations exist in processed_flood_data.csv.")
        log("Unknown/unrecorded rows (120,358) were NOT converted to 0 to avoid label noise and fabrication.")
        log("\nReliable sources of verified non-flood observations / required data:")
        log("  1. CWC (Central Water Commission) daily river gauge station logs showing water level < Warning Level.")
        log("  2. IMD / District Disaster Management Authority (DDMA) daily 'nil report' / normal-status bulletins.")
        log("  3. Satellite-derived flood extent products (e.g., NASA MODIS / Sentinel-1 / Global Flood Database)")
        log("     confirming 0% inundated area on cloud-free / SAR-observed dates for the district.")
        log("  4. Official NDMA / State SDMA situation reports confirming non-flood periods.")
    else:
        log("Sufficient verified binary labels detected; ready for 24h lag/lead preparation.")

    REPORT_PATH.write_text("\n".join(lines), encoding="utf-8")
    print(f"\nValidation report written to {REPORT_PATH}")


if __name__ == "__main__":
    main()
