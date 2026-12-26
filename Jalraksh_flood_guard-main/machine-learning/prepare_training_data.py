"""Prepare 24-hour-ahead flood forecast training dataset (academic prototype).

Reads data/processed_flood_data.csv (without modifying it) and builds
data/training_dataset.csv with strictly causal prediction-time features (day t)
aligned to next-day flood occurrence (day t+1).

Negative examples are explicitly marked as proxy labels (not verified non-flood
observations) and are never blindly converted from all unknown records.
"""
from __future__ import annotations

from pathlib import Path

import pandas as pd

BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
PROCESSED_CSV = DATA_DIR / "processed_flood_data.csv"
TRAINING_CSV = DATA_DIR / "training_dataset.csv"
REPORT_PATH = BASE_DIR / "training_data_report.txt"

INPUT_FEATURES = [
    "latitude",
    "longitude",
    "precipitation_sum",
    "temperature_2m_mean",
    "relative_humidity_2m_mean",
    "soil_moisture_0_to_7cm_mean",
    "river_discharge",
    "precip_3d_sum",
    "precip_7d_sum",
    "river_discharge_3d_mean",
    "soil_moisture_3d_mean",
    "month",
]


def main() -> None:
    df = pd.read_csv(PROCESSED_CSV, low_memory=False)
    df["time"] = pd.to_datetime(df["time"], errors="coerce").dt.normalize()
    df = df.sort_values(["district", "state", "time"]).reset_index(drop=True)

    print("Inspected processed_flood_data.csv:", df.shape)
    print("Columns:", df.columns.tolist())

    # 1. Compute strictly causal prediction-time features (using only data <= day t)
    grp = df.groupby(["district", "state"], group_keys=False)
    df["precip_3d_sum"] = grp["precipitation_sum"].transform(
        lambda s: s.rolling(3, min_periods=1).sum()
    )
    df["precip_7d_sum"] = grp["precipitation_sum"].transform(
        lambda s: s.rolling(7, min_periods=1).sum()
    )
    df["river_discharge_3d_mean"] = grp["river_discharge"].transform(
        lambda s: s.rolling(3, min_periods=1).mean()
    )
    df["soil_moisture_3d_mean"] = grp["soil_moisture_0_to_7cm_mean"].transform(
        lambda s: s.rolling(3, min_periods=1).mean()
    )
    df["month"] = df["time"].dt.month

    # District-level median discharge (computed on historical baseline) for dry-condition check
    df["dist_median_discharge"] = grp["river_discharge"].transform("median")

    # 2. Align target with the following day (t + 1 day) within the same (district, state)
    df["next_time"] = grp["time"].shift(-1)
    df["next_flood_occurred"] = grp["flood_occurred"].shift(-1)
    # Ensure consecutive calendar day (exactly +1 day)
    df = df[df["next_time"] == df["time"] + pd.Timedelta(days=1)].copy()

    # 3. Build +/- 14-day state-level flood buffer and active (district, state, year) set
    verified_floods = df[df["flood_occurred"] == 1][["district", "state", "time"]].copy()
    active_district_years = set(
        zip(
            verified_floods["district"],
            verified_floods["state"],
            verified_floods["time"].dt.year,
        )
    )

    state_flood_dates = df[df["flood_occurred"] == 1][["state", "time"]].drop_duplicates()
    state_buffer_set: set[tuple[str, pd.Timestamp]] = set()
    for _, r in state_flood_dates.iterrows():
        st = r["state"]
        dt = r["time"]
        for offset in range(-14, 15):
            state_buffer_set.add((st, dt + pd.Timedelta(days=offset)))

    # 4. Assign verified positives (1) and transparent proxy negatives (0)
    targets: list[int | None] = []
    sources: list[str | None] = []

    for _, row in df.iterrows():
        next_val = row["next_flood_occurred"]
        if pd.notna(next_val) and int(next_val) == 1:
            targets.append(1)
            sources.append("verified_historical_flood")
            continue

        # Candidate proxy non-flood:
        # - District had active flood reporting in that year (not an unmonitored gap)
        # - Target date (t+1) and prediction date (t) are outside +/-14-day state flood buffer
        # - Low rainfall & non-elevated river discharge at prediction time t
        dt = row["time"]
        next_dt = row["next_time"]
        st = row["state"]
        dist = row["district"]

        in_active_year = (dist, st, next_dt.year) in active_district_years
        outside_buffer = (st, dt) not in state_buffer_set and (st, next_dt) not in state_buffer_set
        dry_conditions = (
            row["precipitation_sum"] <= 2.0
            and row["precip_7d_sum"] <= 15.0
            and row["river_discharge"] <= row["dist_median_discharge"]
        )

        if in_active_year and outside_buffer and dry_conditions:
            targets.append(0)
            sources.append("proxy_non_flood")
        else:
            targets.append(None)
            sources.append(None)

    df["target_flood_next_24h"] = targets
    df["label_source"] = sources

    # Keep only labeled rows (verified positives + selected proxy negatives)
    train_df = df.dropna(subset=["target_flood_next_24h"]).copy()
    train_df["target_flood_next_24h"] = train_df["target_flood_next_24h"].astype(int)

    # Select only prediction-time features + identifiers + target/label_source
    # (Explicitly excludes flood_uei, main_cause, event_source, etc.)
    output_cols = (
        ["time", "next_time", "district", "state"]
        + INPUT_FEATURES
        + ["target_flood_next_24h", "label_source"]
    )
    train_df = train_df[output_cols].rename(columns={"next_time": "target_date"})
    train_df = train_df.sort_values(["time", "district", "state"]).reset_index(drop=True)

    train_df.to_csv(TRAINING_CSV, index=False)

    pos_count = int((train_df["target_flood_next_24h"] == 1).sum())
    neg_count = int((train_df["target_flood_next_24h"] == 0).sum())
    total_count = len(train_df)
    pos_pct = (pos_count / total_count * 100.0) if total_count else 0.0
    neg_pct = (neg_count / total_count * 100.0) if total_count else 0.0

    report_lines = [
        "========================================================================",
        "FLOODGUARD AI - 24-HOUR FORECAST TRAINING DATASET REPORT (PROTOTYPE)",
        "========================================================================",
        "",
        f"Output file: {TRAINING_CSV}",
        f"Total samples: {total_count}",
        f"Positive samples (verified_historical_flood, target=1): {pos_count} ({pos_pct:.2f}%)",
        f"Proxy negative samples (proxy_non_flood, target=0):     {neg_count} ({neg_pct:.2f}%)",
        f"Class ratio (pos : proxy_neg): 1 : {neg_count / pos_count:.2f}" if pos_count else "Class ratio: N/A",
        f"Districts covered: {train_df[['district', 'state']].drop_duplicates().shape[0]}",
        f"Prediction date range: {train_df['time'].min().date()} to {train_df['time'].max().date()}",
        "",
        "Model Input Features (strictly available at prediction time t):",
        *[f"  - {c}" for c in INPUT_FEATURES],
        "",
        "Target & Provenance Columns (excluded from model input features):",
        "  - target_flood_next_24h (1 = flood on t+1, 0 = proxy non-flood on t+1)",
        "  - label_source ('verified_historical_flood' vs 'proxy_non_flood')",
        "",
        "Missing Values in training_dataset.csv:",
        *[f"  - {col}: {int(cnt)}" for col, cnt in train_df.isnull().sum().items()],
        "",
        "Labelling Assumptions & Limitations:",
        "  1. Academic Prototype Only: Not a certified operational flood warning system.",
        "  2. Proxy Negative Labels: True verified non-flood observations are unavailable;",
        "     negative examples (0) are proxy candidates selected only when:",
        "       - The district had active flood reporting in that year,",
        "       - Both t and t+1 are outside a +/-14-day buffer of any flood in the state,",
        "       - Prediction-time conditions are dry (precip <= 2mm, 7d_precip <= 15mm,",
        "         river_discharge <= district historical median).",
        "  3. Unknown records not meeting these criteria (e.g. monsoon/uncertain days)",
        "     were excluded rather than blindly converted to 0.",
        "  4. Leakage Prevention: Targets align with day t+1 while features use only",
        "     day t and past rolling windows. Event IDs (UEI), causes, and future",
        "     weather are excluded from input features.",
    ]

    REPORT_PATH.write_text("\n".join(report_lines), encoding="utf-8")
    print("\n" + "\n".join(report_lines))


if __name__ == "__main__":
    main()
