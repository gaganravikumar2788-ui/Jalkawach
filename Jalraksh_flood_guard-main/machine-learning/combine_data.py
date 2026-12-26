"""Task 3: Combine historical weather and river discharge datasets by location and date."""
from __future__ import annotations

from pathlib import Path

import pandas as pd

DATA_DIR = Path(__file__).resolve().parent / "data"
WEATHER_CSV = DATA_DIR / "historical_weather.csv"
RIVER_CSV = DATA_DIR / "historical_river.csv"
COMBINED_CSV = DATA_DIR / "combined_data.csv"


def main() -> None:
    weather = pd.read_csv(WEATHER_CSV)
    river = pd.read_csv(RIVER_CSV)

    weather["time"] = pd.to_datetime(weather["time"])
    river["time"] = pd.to_datetime(river["time"])

    weather = weather.drop_duplicates(subset=["time", "district", "state"])
    river = river.drop_duplicates(subset=["time", "district", "state"])

    combined = pd.merge(
        weather,
        river[["time", "district", "state", "river_discharge"]],
        on=["time", "district", "state"],
        how="inner",
    )

    print("Merged dataset shape before dropping missing values:", combined.shape)
    print("Missing values per column:\n", combined.isnull().sum())

    feature_cols = [
        "precipitation_sum",
        "temperature_2m_mean",
        "relative_humidity_2m_mean",
        "soil_moisture_0_to_7cm_mean",
        "river_discharge",
    ]
    combined = combined.dropna(subset=feature_cols).copy()
    combined = combined.sort_values(["district", "state", "time"]).reset_index(drop=True)

    combined.to_csv(COMBINED_CSV, index=False)
    print(f"\nSaved {len(combined)} clean combined rows to {COMBINED_CSV}")


if __name__ == "__main__":
    main()
