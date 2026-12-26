"""Preprocess and match historical weather, river discharge, and India Flood Inventory datasets.

Strictly avoids fabricating data, generating artificial labels, or assuming that
missing/unmatched flood inventory records mean no flood occurred.
"""
from __future__ import annotations

from pathlib import Path

import pandas as pd

DATA_DIR = Path(__file__).resolve().parent / "data"
WEATHER_CSV = DATA_DIR / "historical_weather.csv"
RIVER_CSV = DATA_DIR / "historical_river.csv"
INVENTORY_CSV = DATA_DIR / "India_Flood_Inventory_v3.csv"
OUTPUT_CSV = DATA_DIR / "processed_flood_data.csv"


def inspect_dataset(name: str, df: pd.DataFrame) -> None:
    print(f"\n--- Inspection: {name} ---")
    print(f"Shape: {df.shape}")
    print("Columns & dtypes:")
    for col, dtype in df.dtypes.items():
        print(f"  - {col}: {dtype}")
    print(f"Exact duplicate rows: {df.duplicated().sum()}")
    nulls = df.isnull().sum()
    nulls = nulls[nulls > 0]
    if nulls.empty:
        print("Missing values: None")
    else:
        print("Missing values:")
        for col, cnt in nulls.items():
            print(f"  - {col}: {cnt}")


def clean_weather(df: pd.DataFrame) -> pd.DataFrame:
    out = df.copy()
    out["time"] = pd.to_datetime(out["time"], errors="coerce").dt.normalize()
    out["district"] = out["district"].astype(str).str.strip()
    out["state"] = out["state"].astype(str).str.strip()

    req_cols = [
        "time",
        "district",
        "state",
        "latitude",
        "longitude",
        "precipitation_sum",
        "temperature_2m_mean",
        "relative_humidity_2m_mean",
        "soil_moisture_0_to_7cm_mean",
    ]
    before = len(out)
    out = out.dropna(subset=req_cols)
    out = out.drop_duplicates(subset=["time", "district", "state"])
    # Validate physical ranges
    out = out[
        (out["precipitation_sum"] >= 0)
        & (out["relative_humidity_2m_mean"].between(0, 100))
        & (out["soil_moisture_0_to_7cm_mean"] >= 0)
    ]
    out["district_key"] = out["district"].str.lower()
    out["state_key"] = out["state"].str.lower()
    print(f"Cleaned weather: {before} -> {len(out)} rows")
    return out.reset_index(drop=True)


def clean_river(df: pd.DataFrame) -> pd.DataFrame:
    out = df.copy()
    out["time"] = pd.to_datetime(out["time"], errors="coerce").dt.normalize()
    out["district"] = out["district"].astype(str).str.strip()
    out["state"] = out["state"].astype(str).str.strip()

    before = len(out)
    # Drop rows with missing/negative river discharge (e.g. coastal cells without river channel)
    out = out.dropna(subset=["time", "district", "state", "river_discharge"])
    out = out[out["river_discharge"] >= 0]
    out = out.drop_duplicates(subset=["time", "district", "state"])
    out["district_key"] = out["district"].str.lower()
    out["state_key"] = out["state"].str.lower()
    print(f"Cleaned river: {before} -> {len(out)} rows")
    return out.reset_index(drop=True)


def clean_flood_inventory(
    df: pd.DataFrame, start_year: int = 2015, end_year: int = 2023
) -> pd.DataFrame:
    out = df.copy()
    out["Start Date"] = pd.to_datetime(out["Start Date"], dayfirst=True, errors="coerce").dt.normalize()
    out["End Date"] = pd.to_datetime(out["End Date"], dayfirst=True, errors="coerce").dt.normalize()
    out["End Date"] = out["End Date"].fillna(out["Start Date"])

    before = len(out)
    out = out.dropna(subset=["Start Date", "Districts", "State"]).copy()
    out = out[out["End Date"] >= out["Start Date"]]
    out = out[
        (out["Start Date"].dt.year >= start_year) & (out["Start Date"].dt.year <= end_year)
    ].copy()

    # Explode multi-district records
    out["district_raw"] = out["Districts"].astype(str).str.split(r"[,;]")
    exploded = out.explode("district_raw").copy()
    exploded["district_key"] = exploded["district_raw"].str.strip().str.lower()
    exploded = exploded[exploded["district_key"] != ""]

    # Handle multi-state records if present
    exploded["state_raw"] = exploded["State"].astype(str).str.split(r"[,;]")
    exploded = exploded.explode("state_raw").copy()
    exploded["state_key"] = exploded["state_raw"].str.strip().str.lower()
    exploded = exploded[exploded["state_key"] != ""]

    print(
        f"Cleaned flood inventory ({start_year}-{end_year}): {before} raw rows -> "
        f"{len(exploded)} district-state-event rows ({exploded['UEI'].nunique()} unique events)"
    )
    return exploded.reset_index(drop=True)


def main() -> None:
    weather_raw = pd.read_csv(WEATHER_CSV)
    river_raw = pd.read_csv(RIVER_CSV)
    inventory_raw = pd.read_csv(INVENTORY_CSV, low_memory=False)

    inspect_dataset("historical_weather.csv", weather_raw)
    inspect_dataset("historical_river.csv", river_raw)
    inspect_dataset("India_Flood_Inventory_v3.csv", inventory_raw)

    weather = clean_weather(weather_raw)
    river = clean_river(river_raw)
    floods = clean_flood_inventory(inventory_raw, 2015, 2023)

    # Merge weather and river discharge by standardized date + district + state
    env_df = pd.merge(
        weather,
        river[["time", "district_key", "state_key", "river_discharge"]],
        on=["time", "district_key", "state_key"],
        how="inner",
    )
    env_df = env_df.drop_duplicates(subset=["time", "district_key", "state_key"]).reset_index(drop=True)

    # Expand verified flood intervals [Start Date, End Date] only for (district_key, state_key)
    # present in env_df, keeping exact provenance (UEI, Main Cause, Event Source).
    env_pairs = set(zip(env_df["district_key"], env_df["state_key"]))
    flood_records: list[dict] = []
    matched_event_ueis: set[str] = set()

    for _, row in floods.iterrows():
        key = (row["district_key"], row["state_key"])
        if key not in env_pairs:
            continue
        matched_event_ueis.add(str(row["UEI"]))
        for dt in pd.date_range(row["Start Date"], row["End Date"], freq="D"):
            flood_records.append(
                {
                    "time": dt,
                    "district_key": row["district_key"],
                    "state_key": row["state_key"],
                    "flood_occurred": 1,
                    "flood_uei": row["UEI"],
                    "main_cause": row.get("Main Cause"),
                    "event_source": row.get("Event Source"),
                }
            )

    if flood_records:
        flood_daily = (
            pd.DataFrame(flood_records)
            .groupby(["time", "district_key", "state_key"], as_index=False)
            .agg(
                {
                    "flood_occurred": "max",
                    "flood_uei": lambda s: "; ".join(sorted(set(str(x) for x in s.dropna()))),
                    "main_cause": lambda s: "; ".join(sorted(set(str(x) for x in s.dropna()))),
                    "event_source": lambda s: "; ".join(sorted(set(str(x) for x in s.dropna()))),
                }
            )
        )
    else:
        flood_daily = pd.DataFrame(
            columns=[
                "time",
                "district_key",
                "state_key",
                "flood_occurred",
                "flood_uei",
                "main_cause",
                "event_source",
            ]
        )

    # Left join: matched flood days get flood_occurred = 1; unmatched days remain <NA>
    # (never assumed to be 0 / no-flood).
    processed = pd.merge(
        env_df,
        flood_daily,
        on=["time", "district_key", "state_key"],
        how="left",
    )
    processed["flood_occurred"] = processed["flood_occurred"].astype("Int64")
    processed["flood_record_status"] = processed["flood_occurred"].apply(
        lambda x: "verified_flood" if pd.notna(x) and x == 1 else "unrecorded_or_unknown"
    )
    processed = processed.drop(columns=["district_key", "state_key"])
    processed = processed.sort_values(["district", "state", "time"]).reset_index(drop=True)

    processed.to_csv(OUTPUT_CSV, index=False)

    matched_rows = int((processed["flood_occurred"] == 1).sum())
    unrecorded_rows = int(processed["flood_occurred"].isna().sum())

    print("\n=== Preprocessing & Matching Summary ===")
    print(f"Saved dataset: {OUTPUT_CSV}")
    print(f"Total records: {len(processed)}")
    print(f"Covered districts: {processed[['district', 'state']].drop_duplicates().shape[0]}")
    print(f"Date range: {processed['time'].min().date()} to {processed['time'].max().date()}")
    print(f"Column names ({len(processed.columns)}): {processed.columns.tolist()}")
    print(f"Matched verified flood-day records (flood_occurred=1): {matched_rows}")
    print(f"Unique historical flood events (UEIs) matched: {len(matched_event_ueis)}")
    print(f"Records with no matching flood entry (flood_occurred=<NA>, not assumed 0): {unrecorded_rows}")
    print("\nMissing values in processed_flood_data.csv:")
    print(processed.isnull().sum())


if __name__ == "__main__":
    main()
