"""Task 1: Geocode top flood-affected Indian districts into data/india_locations.csv."""
from __future__ import annotations

import time
from pathlib import Path

import pandas as pd
import requests

DATA_DIR = Path(__file__).resolve().parent / "data"
FLOODS_CSV = DATA_DIR / "floods_2015_2023.csv"
LOCATIONS_CSV = DATA_DIR / "india_locations.csv"

OPEN_METEO_GEOCODE_URL = "https://geocoding-api.open-meteo.com/v1/search"
NOMINATIM_SEARCH_URL = "https://nominatim.openstreetmap.org/search"


def geocode_district(district: str, state: str) -> tuple[float | None, float | None, str]:
    """Query Open-Meteo Geocoding API (with Nominatim fallback) for a district in India."""
    # 1. Open-Meteo Geocoding API
    try:
        resp = requests.get(
            OPEN_METEO_GEOCODE_URL,
            params={"name": district, "count": 10, "language": "en", "format": "json"},
            timeout=10,
        )
        if resp.ok:
            results = resp.json().get("results") or []
            india_results = [r for r in results if r.get("country_code") == "IN"]
            # Prefer exact state match
            state_lower = state.strip().lower()
            for r in india_results:
                admin1 = (r.get("admin1") or "").strip().lower()
                if state_lower and (state_lower in admin1 or admin1 in state_lower):
                    return float(r["latitude"]), float(r["longitude"]), "open-meteo-geocoding"
    except Exception:
        pass

    # 2. Nominatim fallback
    try:
        resp = requests.get(
            NOMINATIM_SEARCH_URL,
            params={
                "q": f"{district}, {state}, India",
                "format": "jsonv2",
                "limit": 1,
                "countrycodes": "in",
            },
            headers={"User-Agent": "FloodGuardAI-ML/1.0"},
            timeout=10,
        )
        if resp.ok:
            items = resp.json()
            if items:
                return float(items[0]["lat"]), float(items[0]["lon"]), "nominatim"
    except Exception:
        pass

    return None, None, "unavailable"


def main(top_n: int = 35) -> None:
    df = pd.read_csv(FLOODS_CSV)
    df = df.dropna(subset=["Districts", "State"]).copy()

    df["District"] = df["Districts"].astype(str).str.split(r"[,;]")
    exploded = df.explode("District")
    exploded["District"] = exploded["District"].str.strip()
    exploded["State"] = exploded["State"].str.strip()
    exploded = exploded[exploded["District"] != ""]

    # Rank (District, State) pairs by flood event frequency in 2015-2023
    counts = (
        exploded.groupby(["District", "State"])
        .size()
        .reset_index(name="flood_events_2015_2023")
        .sort_values("flood_events_2015_2023", ascending=False)
    )

    # Pick top_n overall while also ensuring broad state representation (at least top 1 per top-15 states)
    top_per_state = counts.drop_duplicates(subset=["State"]).head(15)
    top_overall = counts.head(top_n)
    selected = (
        pd.concat([top_overall, top_per_state], ignore_index=True)
        .drop_duplicates(subset=["District", "State"])
        .sort_values("flood_events_2015_2023", ascending=False)
        .reset_index(drop=True)
    )

    rows = []
    for _, row in selected.iterrows():
        district = row["District"]
        state = row["State"]
        lat, lon, source = geocode_district(district, state)
        if lat is None or lon is None:
            print(f"[SKIP] Could not geocode: {district}, {state}")
            continue
        rows.append(
            {
                "district": district,
                "state": state,
                "latitude": round(lat, 4),
                "longitude": round(lon, 4),
                "flood_events_2015_2023": int(row["flood_events_2015_2023"]),
                "geocode_source": source,
            }
        )
        print(f"[OK] {district}, {state} -> ({lat:.4f}, {lon:.4f}) [{source}]")
        time.sleep(0.15)

    out_df = pd.DataFrame(rows).drop_duplicates(subset=["district", "state"])
    out_df.to_csv(LOCATIONS_CSV, index=False)
    print(f"\nSaved {len(out_df)} geocoded districts to {LOCATIONS_CSV}")


if __name__ == "__main__":
    main()
