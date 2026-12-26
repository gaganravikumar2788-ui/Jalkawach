"""Task 2a: Collect historical daily weather (2015-2023) from Open-Meteo Archive API for all locations in data/india_locations.csv."""
from __future__ import annotations

import time
from pathlib import Path

import pandas as pd
import requests

DATA_DIR = Path(__file__).resolve().parent / "data"
LOCATIONS_CSV = DATA_DIR / "india_locations.csv"
WEATHER_CSV = DATA_DIR / "historical_weather.csv"

ARCHIVE_URL = "https://archive-api.open-meteo.com/v1/archive"
DAILY_VARS = [
    "precipitation_sum",
    "temperature_2m_mean",
    "relative_humidity_2m_mean",
    "soil_moisture_0_to_7cm_mean",
]


def fetch_batch(batch_df: pd.DataFrame) -> list[pd.DataFrame]:
    lats = ",".join(str(x) for x in batch_df["latitude"].tolist())
    lons = ",".join(str(x) for x in batch_df["longitude"].tolist())
    params = {
        "latitude": lats,
        "longitude": lons,
        "start_date": "2015-01-01",
        "end_date": "2023-12-31",
        "daily": DAILY_VARS,
        "timezone": "Asia/Kolkata",
    }
    for attempt in range(4):
        try:
            resp = requests.get(ARCHIVE_URL, params=params, timeout=180)
        except requests.exceptions.RequestException as exc:
            wait_s = 10 * (attempt + 1)
            print(f"[RETRY] Network error ({type(exc).__name__}), waiting {wait_s}s...")
            time.sleep(wait_s)
            continue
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
    raise RuntimeError("Failed Open-Meteo Archive request after retries")


def main(batch_size: int = 2) -> None:
    locations = pd.read_csv(LOCATIONS_CSV).dropna(subset=["latitude", "longitude"])
    locations = locations.drop_duplicates(subset=["district", "state"]).reset_index(drop=True)

    all_frames: list[pd.DataFrame] = []
    done_keys: set[tuple[str, str]] = set()
    if WEATHER_CSV.exists():
        existing = pd.read_csv(WEATHER_CSV)
        if {"district", "state", "time"}.issubset(existing.columns):
            counts = existing.groupby(["district", "state"]).size()
            done_keys = {k for k, cnt in counts.items() if cnt >= 3200}
            if done_keys:
                keep_mask = existing.apply(lambda r: (r["district"], r["state"]) in done_keys, axis=1)
                all_frames.append(existing[keep_mask].copy())

    remaining = locations[
        ~locations.apply(lambda r: (r["district"], r["state"]) in done_keys, axis=1)
    ].reset_index(drop=True)
    print(f"Collecting 2015-2023 historical weather for {len(remaining)} remaining locations (already done: {len(done_keys)})...")

    DATA_DIR.mkdir(parents=True, exist_ok=True)
    for start in range(0, len(remaining), batch_size):
        batch = remaining.iloc[start : start + batch_size]
        frames = fetch_batch(batch)
        all_frames.extend(frames)
        weather_df = pd.concat(all_frames, ignore_index=True)
        weather_df = weather_df.drop_duplicates(subset=["time", "district", "state"]).reset_index(drop=True)
        weather_df.to_csv(WEATHER_CSV, index=False)
        print(f"Fetched & saved weather batch {start + 1}-{start + len(batch)} / {len(remaining)}")
        time.sleep(0.5)

    weather_df = pd.concat(all_frames, ignore_index=True)
    weather_df = weather_df.drop_duplicates(subset=["time", "district", "state"]).reset_index(drop=True)
    weather_df.to_csv(WEATHER_CSV, index=False)
    print(f"\nSaved {len(weather_df)} weather rows to {WEATHER_CSV}")
    print("Missing values per column:\n", weather_df.isnull().sum())


if __name__ == "__main__":
    main()
