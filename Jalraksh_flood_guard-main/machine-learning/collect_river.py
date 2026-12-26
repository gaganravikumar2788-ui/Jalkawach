"""Task 2b: Collect historical daily river discharge (2015-2023) from Open-Meteo Flood API for all locations in data/india_locations.csv."""
from __future__ import annotations

import time
from pathlib import Path

import pandas as pd
import requests

DATA_DIR = Path(__file__).resolve().parent / "data"
LOCATIONS_CSV = DATA_DIR / "india_locations.csv"
RIVER_CSV = DATA_DIR / "historical_river.csv"

FLOOD_URL = "https://flood-api.open-meteo.com/v1/flood"


def fetch_batch(batch_df: pd.DataFrame) -> list[pd.DataFrame]:
    lats = ",".join(str(x) for x in batch_df["latitude"].tolist())
    lons = ",".join(str(x) for x in batch_df["longitude"].tolist())
    params = {
        "latitude": lats,
        "longitude": lons,
        "start_date": "2015-01-01",
        "end_date": "2023-12-31",
        "daily": "river_discharge",
    }
    for attempt in range(4):
        resp = requests.get(FLOOD_URL, params=params, timeout=120)
        if resp.status_code == 429:
            wait_s = 15 * (attempt + 1)
            print(f"[RATE LIMIT] Waiting {wait_s}s before retry...")
            time.sleep(wait_s)
            continue
        resp.raise_for_status()
        payload = resp.json()
        items = payload if isinstance(payload, list) else [payload]
        frames = []
        for idx, (_, loc) in enumerate(batch_df.iterrows()):
            if idx >= len(items):
                continue
            daily = items[idx].get("daily")
            if not daily:
                continue
            df = pd.DataFrame(daily)
            df["latitude"] = loc["latitude"]
            df["longitude"] = loc["longitude"]
            df["district"] = loc["district"]
            df["state"] = loc["state"]
            frames.append(df)
        return frames
    raise RuntimeError("Failed Open-Meteo Flood request after retries")


def main(batch_size: int = 10) -> None:
    locations = pd.read_csv(LOCATIONS_CSV).dropna(subset=["latitude", "longitude"])
    locations = locations.drop_duplicates(subset=["district", "state"]).reset_index(drop=True)
    print(f"Collecting 2015-2023 river discharge for {len(locations)} locations...")

    all_frames: list[pd.DataFrame] = []
    for start in range(0, len(locations), batch_size):
        batch = locations.iloc[start : start + batch_size]
        frames = fetch_batch(batch)
        all_frames.extend(frames)
        print(f"Fetched river batch {start + 1}-{start + len(batch)} / {len(locations)}")
        time.sleep(1.0)

    river_df = pd.concat(all_frames, ignore_index=True)
    river_df = river_df.drop_duplicates(subset=["time", "district", "state"]).reset_index(drop=True)

    DATA_DIR.mkdir(parents=True, exist_ok=True)
    river_df.to_csv(RIVER_CSV, index=False)
    print(f"\nSaved {len(river_df)} river discharge rows to {RIVER_CSV}")
    print("Missing values per column:\n", river_df.isnull().sum())


if __name__ == "__main__":
    main()
