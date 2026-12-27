"""Reusable ML flood prediction, geocoding, coverage, and advisory service."""
from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
import csv
from datetime import datetime, timedelta, timezone
from functools import lru_cache
import math
import io
from pathlib import Path
import time
from typing import Any

import joblib
import pandas as pd
import requests
from django.conf import settings

OPEN_METEO_FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
OPEN_METEO_FLOOD_URL = "https://flood-api.open-meteo.com/v1/flood"
OPEN_METEO_GEOCODE_URL = "https://geocoding-api.open-meteo.com/v1/search"
MET_NO_LOCATIONFORECAST_URL = "https://api.met.no/weatherapi/locationforecast/2.0/compact"
NASA_POWER_DAILY_URL = "https://power.larc.nasa.gov/api/temporal/daily/point"
NOMINATIM_REVERSE_URL = "https://nominatim.openstreetmap.org/reverse"
NDMA_SACHET_CAP_URL = "https://sachet.ndma.gov.in/cap_public_website/FetchAllAlertDetails"
OVERPASS_API_URL = "https://overpass-api.de/api/interpreter"
OVERPASS_FALLBACK_URL = "https://overpass.kumi.systems/api/interpreter"
LGD_VILLAGE_API = "https://mchittineni.github.io/india-village-finder/api/v1"
LGD_STATE_SLUGS = {
    "Andhra Pradesh": "andhra_pradesh",
    "Karnataka": "karnataka",
    "Kerala": "kerala",
    "Tamil Nadu": "tamil_nadu",
    "Telangana": "telangana",
}

INDIAN_STATES_AND_UTS = [
    "Andhra Pradesh", "Arunachal Pradesh", "Assam", "Bihar", "Chhattisgarh",
    "Goa", "Gujarat", "Haryana", "Himachal Pradesh", "Jharkhand", "Karnataka",
    "Kerala", "Madhya Pradesh", "Maharashtra", "Manipur", "Meghalaya", "Mizoram",
    "Nagaland", "Odisha", "Punjab", "Rajasthan", "Sikkim", "Tamil Nadu", "Telangana",
    "Tripura", "Uttar Pradesh", "Uttarakhand", "West Bengal", "Andaman and Nicobar Islands",
    "Chandigarh", "Dadra and Nagar Haveli and Daman and Diu", "Delhi", "Jammu and Kashmir",
    "Ladakh", "Lakshadweep", "Puducherry",
]

BASE_PROJECT_DIR = Path(settings.BASE_DIR).parent
DEFAULT_MODEL_PATH = BASE_PROJECT_DIR / "machine-learning" / "models" / "flood_random_forest.joblib"
TRAINING_LOCATIONS_CSV = BASE_PROJECT_DIR / "machine-learning" / "data" / "india_locations.csv"

PROTOTYPE_DISCLAIMER = (
    "Model estimate trained with proxy non-flood labels, not verified flood "
    "observations. It uses Open-Meteo weather and GloFAS inputs and does not "
    "establish operational accuracy. Follow official government alerts."
)

FLOOD_PRONE_REGIONS_CATALOG: list[dict[str, Any]] = [
    # Assam
    {"id": "assam_guwahati", "name": "Guwahati", "district": "Kamrup Metro", "state": "Assam", "latitude": 26.1445, "longitude": 91.7362},
    {"id": "assam_dibrugarh", "name": "Dibrugarh", "district": "Dibrugarh", "state": "Assam", "latitude": 27.4728, "longitude": 94.9120},
    {"id": "assam_barpeta", "name": "Barpeta", "district": "Barpeta", "state": "Assam", "latitude": 26.3229, "longitude": 91.0063},
    {"id": "assam_silchar", "name": "Silchar", "district": "Cachar", "state": "Assam", "latitude": 24.8333, "longitude": 92.7789},
    # Seven Sisters coverage: central flood-prone districts for local map samples.
    {"id": "arunachal_pasighat", "name": "Pasighat", "district": "East Siang", "state": "Arunachal Pradesh", "latitude": 28.0669, "longitude": 95.3268},
    {"id": "arunachal_itanagar", "name": "Itanagar", "district": "Papum Pare", "state": "Arunachal Pradesh", "latitude": 27.0844, "longitude": 93.6053},
    {"id": "manipur_imphal", "name": "Imphal", "district": "Imphal West", "state": "Manipur", "latitude": 24.8170, "longitude": 93.9368},
    {"id": "manipur_thoubal", "name": "Thoubal", "district": "Thoubal", "state": "Manipur", "latitude": 24.6388, "longitude": 94.0100},
    {"id": "meghalaya_tura", "name": "Tura", "district": "West Garo Hills", "state": "Meghalaya", "latitude": 25.5140, "longitude": 90.2020},
    {"id": "meghalaya_shillong", "name": "Shillong", "district": "East Khasi Hills", "state": "Meghalaya", "latitude": 25.5788, "longitude": 91.8933},
    {"id": "mizoram_aizawl", "name": "Aizawl", "district": "Aizawl", "state": "Mizoram", "latitude": 23.7271, "longitude": 92.7176},
    {"id": "mizoram_lunglei", "name": "Lunglei", "district": "Lunglei", "state": "Mizoram", "latitude": 22.8897, "longitude": 92.7360},
    {"id": "nagaland_dimapur", "name": "Dimapur", "district": "Dimapur", "state": "Nagaland", "latitude": 25.9091, "longitude": 93.7266},
    {"id": "nagaland_kohima", "name": "Kohima", "district": "Kohima", "state": "Nagaland", "latitude": 25.6751, "longitude": 94.1086},
    {"id": "tripura_agartala", "name": "Agartala", "district": "West Tripura", "state": "Tripura", "latitude": 23.8315, "longitude": 91.2868},
    {"id": "tripura_sonamura", "name": "Sonamura", "district": "Sepahijala", "state": "Tripura", "latitude": 23.4758, "longitude": 91.2659},
    # Bihar
    {"id": "bihar_patna", "name": "Patna", "district": "Patna", "state": "Bihar", "latitude": 25.5941, "longitude": 85.1376},
    {"id": "bihar_muzaffarpur", "name": "Muzaffarpur", "district": "Muzaffarpur", "state": "Bihar", "latitude": 26.1209, "longitude": 85.3647},
    {"id": "bihar_darbhanga", "name": "Darbhanga", "district": "Darbhanga", "state": "Bihar", "latitude": 26.1542, "longitude": 85.8918},
    {"id": "bihar_bhagalpur", "name": "Bhagalpur", "district": "Bhagalpur", "state": "Bihar", "latitude": 25.2425, "longitude": 86.9842},
    # Kerala
    {"id": "kerala_tvm", "name": "Thiruvananthapuram", "district": "Thiruvananthapuram", "state": "Kerala", "latitude": 8.5241, "longitude": 76.9366},
    {"id": "kerala_wayanad", "name": "Wayanad", "district": "Wayanad", "state": "Kerala", "latitude": 11.6854, "longitude": 76.1320},
    {"id": "kerala_kochi", "name": "Kochi", "district": "Ernakulam", "state": "Kerala", "latitude": 9.9312, "longitude": 76.2673},
    {"id": "kerala_alappuzha", "name": "Alappuzha", "district": "Alappuzha", "state": "Kerala", "latitude": 9.4981, "longitude": 76.3388},
    # Maharashtra
    {"id": "mh_mumbai", "name": "Mumbai", "district": "Mumbai", "state": "Maharashtra", "latitude": 19.0760, "longitude": 72.8777},
    {"id": "mh_pune", "name": "Pune", "district": "Pune", "state": "Maharashtra", "latitude": 18.5204, "longitude": 73.8567},
    {"id": "mh_nagpur", "name": "Nagpur", "district": "Nagpur", "state": "Maharashtra", "latitude": 21.1458, "longitude": 79.0882},
    {"id": "mh_kolhapur", "name": "Kolhapur", "district": "Kolhapur", "state": "Maharashtra", "latitude": 16.7050, "longitude": 74.2433},
    # West Bengal
    {"id": "wb_kolkata", "name": "Kolkata", "district": "Kolkata", "state": "West Bengal", "latitude": 22.5726, "longitude": 88.3639},
    {"id": "wb_malda", "name": "Malda", "district": "Malda", "state": "West Bengal", "latitude": 25.0108, "longitude": 88.1411},
    {"id": "wb_jalpaiguri", "name": "Jalpaiguri", "district": "Jalpaiguri", "state": "West Bengal", "latitude": 26.5435, "longitude": 88.7194},
    # Odisha
    {"id": "od_cuttack", "name": "Cuttack", "district": "Cuttack", "state": "Odisha", "latitude": 20.4625, "longitude": 85.8828},
    {"id": "od_puri", "name": "Puri", "district": "Puri", "state": "Odisha", "latitude": 19.8135, "longitude": 85.8312},
    {"id": "od_balasore", "name": "Balasore", "district": "Balasore", "state": "Odisha", "latitude": 21.4934, "longitude": 86.9135},
    # Uttar Pradesh
    {"id": "up_gorakhpur", "name": "Gorakhpur", "district": "Gorakhpur", "state": "Uttar Pradesh", "latitude": 26.7606, "longitude": 83.3732},
    {"id": "up_varanasi", "name": "Varanasi", "district": "Varanasi", "state": "Uttar Pradesh", "latitude": 25.3176, "longitude": 82.9739},
    {"id": "up_sitapur", "name": "Sitapur", "district": "Sitapur", "state": "Uttar Pradesh", "latitude": 27.5619, "longitude": 80.6826},
    # Andhra Pradesh
    {"id": "ap_vijayawada", "name": "Vijayawada", "district": "Krishna", "state": "Andhra Pradesh", "latitude": 16.5062, "longitude": 80.6480},
    {"id": "ap_rajahmundry", "name": "Rajahmundry", "district": "East Godavari", "state": "Andhra Pradesh", "latitude": 17.0005, "longitude": 81.8040},
    {"id": "ap_visakhapatnam", "name": "Visakhapatnam", "district": "Visakhapatnam", "state": "Andhra Pradesh", "latitude": 17.6868, "longitude": 83.2185},
    # Karnataka
    {"id": "ka_bengaluru", "name": "Bengaluru", "district": "Bengaluru Urban", "state": "Karnataka", "latitude": 12.9716, "longitude": 77.5946},
    {"id": "ka_mangaluru", "name": "Mangaluru", "district": "Dakshina Kannada", "state": "Karnataka", "latitude": 12.9141, "longitude": 74.8560},
    {"id": "ka_belagavi", "name": "Belagavi", "district": "Belagavi", "state": "Karnataka", "latitude": 15.8497, "longitude": 74.4977},
]

_HTTP_SESSION = requests.Session()
_PREDICTION_CACHE: dict[tuple[float, float], tuple[float, dict[str, Any]]] = {}
_REVERSE_GEO_CACHE: dict[tuple[float, float], dict[str, Any]] = {}
_NDMA_CACHE: tuple[float, dict[str, Any]] | None = None
_CACHE_TTL_SECONDS = 180.0
_VILLAGES_CACHE: dict[str, tuple[float, list[dict[str, Any]]]] = {}
_VILLAGES_CACHE_TTL_SECONDS = 21600.0


class ModelLoadError(RuntimeError):
    """Raised when the trained Random Forest artifact cannot be loaded."""


class EnvironmentalDataError(RuntimeError):
    """Raised when live environmental APIs fail or return missing required values."""

    def __init__(self, message: str, missing_fields: list[str] | None = None, status_code: int = 503):
        super().__init__(message)
        self.missing_fields = missing_fields or []
        self.status_code = status_code


@lru_cache(maxsize=1)
def load_flood_model() -> dict[str, Any]:
    model_path = Path(getattr(settings, "FLOOD_MODEL_PATH", DEFAULT_MODEL_PATH))
    if not model_path.exists():
        raise ModelLoadError(f"Trained model file not found at: {model_path}")
    try:
        artifact = joblib.load(model_path)
    except Exception as exc:
        raise ModelLoadError(f"Failed to load joblib model: {exc}") from exc

    if not isinstance(artifact, dict) or "pipeline" not in artifact or "feature_columns" not in artifact:
        raise ModelLoadError("Invalid model artifact format: missing 'pipeline' or 'feature_columns'.")

    clf = artifact["pipeline"].named_steps.get("classifier")
    if clf is not None and hasattr(clf, "n_jobs"):
        clf.n_jobs = 1
    return artifact


@lru_cache(maxsize=1)
def _load_training_locations() -> list[dict[str, Any]]:
    if not TRAINING_LOCATIONS_CSV.exists():
        return []
    df = pd.read_csv(TRAINING_LOCATIONS_CSV).dropna(subset=["latitude", "longitude"])
    # Chennai was excluded during preprocessing due to missing GloFAS river discharge
    df = df[df["district"].str.lower() != "chennai"]
    return df[["district", "state", "latitude", "longitude"]].to_dict("records")


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return round(2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a)), 1)


def check_training_coverage(lat: float, lon: float) -> dict[str, Any]:
    locs = _load_training_locations()
    if not locs:
        return {
            "within_training_coverage": False,
            "nearest_trained_district": None,
            "distance_km": None,
            "coverage_note": "Training location catalog unavailable; treat estimate as unvalidated.",
        }
    nearest = min(locs, key=lambda r: haversine_km(lat, lon, float(r["latitude"]), float(r["longitude"])))
    dist = haversine_km(lat, lon, float(nearest["latitude"]), float(nearest["longitude"]))
    within = dist <= 75.0
    nearest_label = f"{nearest['district']}, {nearest['state']}"
    note = (
        f"Within training coverage ({dist} km from {nearest_label})."
        if within
        else f"Outside the 44-district training coverage ({dist} km from nearest trained district: {nearest_label}). Unvalidated model extrapolation."
    )
    return {
        "within_training_coverage": within,
        "nearest_trained_district": nearest_label,
        "distance_km": dist,
        "coverage_note": note,
    }


def reverse_geocode_india(lat: float, lon: float) -> dict[str, Any]:
    cache_key = (round(lat, 3), round(lon, 3))
    if cache_key in _REVERSE_GEO_CACHE:
        return _REVERSE_GEO_CACHE[cache_key]

    try:
        resp = _HTTP_SESSION.get(
            NOMINATIM_REVERSE_URL,
            params={"lat": lat, "lon": lon, "format": "jsonv2", "zoom": 10},
            headers={"User-Agent": "FloodGuardAI/1.0 (local-dev)"},
            timeout=5,
        )
        if resp.ok:
            data = resp.json()
            addr = data.get("address", {}) or {}
            city = (
                addr.get("city")
                or addr.get("town")
                or addr.get("village")
                or addr.get("suburb")
                or addr.get("state_district")
            )
            district = addr.get("state_district") or addr.get("county") or city
            state = addr.get("state")
            parts = [p for p in (city or district, state) if p]
            result = {
                "name": ", ".join(parts) if parts else f"{lat:.4f}, {lon:.4f}",
                "city": city or district or "",
                "district": district or city or "",
                "state": state or "",
                "resolved": bool(parts),
            }
            _REVERSE_GEO_CACHE[cache_key] = result
            return result
    except Exception:
        pass

    return {
        "name": f"{lat:.4f}, {lon:.4f}",
        "city": "",
        "district": "",
        "state": "",
        "resolved": False,
    }


def search_india_locations(query: str, count: int = 12) -> dict[str, Any]:
    q_lower = query.strip().lower()
    results: list[dict[str, Any]] = []
    seen_coords: set[tuple[float, float]] = set()

    def _add_result(name: str, district: str, state: str, lat: float, lon: float) -> None:
        key = (round(lat, 2), round(lon, 2))
        if key in seen_coords:
            return
        seen_coords.add(key)
        parts = [p for p in (name, state) if p]
        results.append(
            {
                "name": name,
                "display_name": ", ".join(parts),
                "district": district or name,
                "state": state,
                "latitude": float(lat),
                "longitude": float(lon),
            }
        )

    # 1. Instant match against curated 9-state catalog & 44-district training catalog
    #    (supports searching by state name like "Assam", district, or city)
    for item in FLOOD_PRONE_REGIONS_CATALOG:
        haystack = f"{item['name']} {item['district']} {item['state']}".lower()
        if q_lower in haystack:
            _add_result(
                item["name"],
                item["district"],
                item["state"],
                float(item["latitude"]),
                float(item["longitude"]),
            )
            if len(results) >= count:
                return {"available": True, "results": results}

    for item in _load_training_locations():
        haystack = f"{item['district']} {item['state']}".lower()
        if q_lower in haystack:
            _add_result(
                str(item["district"]),
                str(item["district"]),
                str(item["state"]),
                float(item["latitude"]),
                float(item["longitude"]),
            )
            if len(results) >= count:
                return {"available": True, "results": results}

    # 2. Live Open-Meteo Geocoding API for any additional Indian cities/towns
    try:
        resp = _HTTP_SESSION.get(
            OPEN_METEO_GEOCODE_URL,
            params={"name": query, "count": count * 2, "language": "en", "format": "json"},
            timeout=3,
        )
        resp.raise_for_status()
        items = resp.json().get("results") or []
        for item in items:
            if item.get("country_code") != "IN":
                continue
            name = item.get("name") or ""
            district = item.get("admin2") or name
            state = item.get("admin1") or ""
            _add_result(name, district, state, float(item["latitude"]), float(item["longitude"]))
            if len(results) >= count:
                break
        return {"available": True, "results": results}
    except Exception as exc:
        if results:
            return {"available": True, "results": results}
        return {"available": False, "error": str(exc), "results": []}


def fetch_indian_villages(state: str) -> list[dict[str, Any]]:
    """Fetch/cache LGD village names where covered, otherwise use OSM place listings."""
    canonical = next((name for name in INDIAN_STATES_AND_UTS if name.casefold() == state.strip().casefold()), None)
    if canonical is None:
        raise ValueError("Choose an Indian state or union territory.")
    cached = _VILLAGES_CACHE.get(canonical)
    now = time.monotonic()
    if cached and now - cached[0] < _VILLAGES_CACHE_TTL_SECONDS:
        return cached[1]

    # The public static mirror is based on the Government of India's LGD and
    # includes complete village rosters for these five states. Use its flat
    # CSV artifact so a state roster needs one request, not hundreds of API calls.
    slug = LGD_STATE_SLUGS.get(canonical)
    if slug:
        csv_url = f"https://github.com/mchittineni/india-village-finder/releases/latest/download/{slug}_villages.csv"
        response = requests.get(csv_url, timeout=35)
        response.raise_for_status()
        reader = csv.DictReader(io.StringIO(response.content.decode("utf-8-sig")))
        rows = list(reader)
        headers = {key.strip().casefold(): key for key in (reader.fieldnames or [])}

        def field(*names: str) -> str | None:
            return next((headers[name] for name in names if name in headers), None)

        village_key = field("village", "village name", "name") or next(
            (key for normalized, key in headers.items() if "village" in normalized and "native" not in normalized), None
        )
        district_key = field("district", "district name") or next(
            (key for normalized, key in headers.items() if "district" in normalized), None
        )
        lat_key = field("lat", "latitude")
        lon_key = field("lon", "longitude", "lng")
        villages: list[dict[str, Any]] = []
        for row in rows:
            name = (row.get(village_key) or "").strip() if village_key else ""
            if not name:
                continue
            try:
                lat = float(row[lat_key]) if lat_key and row.get(lat_key) else None
                lon = float(row[lon_key]) if lon_key and row.get(lon_key) else None
            except (TypeError, ValueError):
                lat, lon = None, None
            villages.append({
                "name": name,
                "district": (row.get(district_key) or "").strip() if district_key else "",
                "state": canonical,
                "latitude": lat,
                "longitude": lon,
                "place_type": "rural",
                "source": "LGD-based village directory",
            })
        villages = [item for item in villages if item["name"]]
        villages.sort(key=lambda item: (str(item["district"]).casefold(), str(item["name"]).casefold()))
        _VILLAGES_CACHE[canonical] = (now, villages)
        return villages

    query = (
        '[out:json][timeout:45];'
        'area["name"="India"]["boundary"="administrative"]["admin_level"="2"]->.india;'
        f'rel(area.india)["name"="{canonical}"]["boundary"="administrative"]["admin_level"="4"]->.stateRel;'
        '.stateRel map_to_area->.stateArea;'
        '('
        'node(area.stateArea)["place"~"^(village|hamlet)$"];'
        'way(area.stateArea)["place"~"^(village|hamlet)$"];'
        'relation(area.stateArea)["place"~"^(village|hamlet)$"];'
        ');out center tags;'
    )
    response = None
    last_error = None
    for endpoint in (OVERPASS_FALLBACK_URL, OVERPASS_API_URL):
        try:
            candidate = _HTTP_SESSION.post(
                endpoint,
                data={"data": query},
                headers={"User-Agent": "Jalkawach/1.0 (https://github.com/gaganravikumar2788-ui/Jalkawach)"},
                timeout=22,
            )
            candidate.raise_for_status()
            response = candidate
            break
        except requests.RequestException as exc:
            last_error = exc
    if response is None:
        raise RuntimeError(f"Village directory providers are unavailable: {last_error}")
    elements = response.json().get("elements") or []
    villages: list[dict[str, Any]] = []
    seen: set[tuple[str, int, int]] = set()
    for element in elements:
        tags = element.get("tags") or {}
        name = str(tags.get("name") or tags.get("name:en") or "").strip()
        center = element.get("center") or element
        lat, lon = center.get("lat"), center.get("lon")
        if not name or lat is None or lon is None:
            continue
        lat, lon = float(lat), float(lon)
        key = (name.casefold(), round(lat * 1000), round(lon * 1000))
        if key in seen:
            continue
        seen.add(key)
        villages.append({
            "name": name,
            "district": tags.get("addr:district") or tags.get("is_in:district") or "",
            "state": canonical,
            "latitude": lat,
            "longitude": lon,
            "place_type": tags.get("place", "village"),
            "source": "OpenStreetMap",
        })
    villages.sort(key=lambda item: (str(item["district"]).casefold(), str(item["name"]).casefold()))
    _VILLAGES_CACHE[canonical] = (now, villages)
    return villages


def fetch_official_ndma_advisories(state: str | None = None, district: str | None = None) -> dict[str, Any]:
    """Fetch live official alerts from NDMA Sachet CAP portal. Never fabricates advisories."""
    global _NDMA_CACHE
    now = time.monotonic()
    if _NDMA_CACHE is not None and (now - _NDMA_CACHE[0]) < 120.0:
        base_payload = _NDMA_CACHE[1]
    else:
        try:
            resp = _HTTP_SESSION.get(
                NDMA_SACHET_CAP_URL,
                headers={"User-Agent": "FloodGuardAI/1.0"},
                timeout=2.5,
            )
            resp.raise_for_status()
            raw = resp.json()
            alerts_raw = raw if isinstance(raw, list) else []
            parsed = []
            for a in alerts_raw:
                dtype = str(a.get("disaster_type") or "")
                msg = str(a.get("warning_message") or "")
                text = f"{dtype} {msg}".lower()
                if any(k in text for k in ("flood", "rain", "cyclone", "thunderstorm", "water")):
                    parsed.append(
                        {
                            "id": str(a.get("identifier") or a.get("alert_id_sdma_autoinc") or ""),
                            "title": f"{dtype or 'Weather'} {a.get('severity') or 'Advisory'}",
                            "area": a.get("area_description") or "India",
                            "severity": a.get("severity") or "Advisory",
                            "message": msg,
                            "effective_start_time": a.get("effective_start_time"),
                            "effective_end_time": a.get("effective_end_time"),
                            "source": a.get("alert_source") or "NDMA Sachet (CAP)",
                            "is_official": True,
                        }
                    )
            base_payload = {
                "available": True,
                "source": "NDMA Sachet (CAP)",
                "advisories": parsed,
            }
            _NDMA_CACHE = (now, base_payload)
        except Exception as exc:
            return {
                "available": False,
                "source": "NDMA Sachet (CAP)",
                "error": f"NDMA Sachet live feed unavailable ({type(exc).__name__})",
                "advisories": [],
            }

    advisories = base_payload["advisories"]
    if state or district:
        st_l = (state or "").strip().lower()
        dt_l = (district or "").strip().lower()
        matched = [
            a
            for a in advisories
            if (st_l and st_l in f"{a['area']} {a['message']} {a['source']}".lower())
            or (dt_l and dt_l in f"{a['area']} {a['message']}".lower())
        ]
    else:
        matched = advisories

    return {
        "available": True,
        "source": "NDMA Sachet (CAP)",
        "advisories": matched,
        "all_india_count": len(advisories),
    }


def categorize_risk(score: float) -> str:
    if score >= 75.0:
        return "Severe"
    if score >= 50.0:
        return "High"
    if score >= 25.0:
        return "Moderate"
    return "Low"


def _compute_today_soil_moisture_0_7cm(hourly: dict[str, Any], today_str: str) -> float | None:
    times = hourly.get("time") or []
    sm_0_1 = hourly.get("soil_moisture_0_to_1cm") or []
    sm_1_3 = hourly.get("soil_moisture_1_to_3cm") or []
    sm_3_9 = hourly.get("soil_moisture_3_to_9cm") or []

    hourly_vals: list[float] = []
    for idx, t in enumerate(times):
        if not str(t).startswith(today_str):
            continue
        v0 = sm_0_1[idx] if idx < len(sm_0_1) else None
        v1 = sm_1_3[idx] if idx < len(sm_1_3) else None
        v3 = sm_3_9[idx] if idx < len(sm_3_9) else None
        if v0 is None or v1 is None or v3 is None:
            continue
        weighted = (1.0 * float(v0) + 2.0 * float(v1) + 4.0 * float(v3)) / 7.0
        hourly_vals.append(weighted)

    if not hourly_vals:
        return None
    return round(sum(hourly_vals) / len(hourly_vals), 5)


def _fetch_weather(lat: float, lon: float) -> dict[str, Any]:
    w_resp = _HTTP_SESSION.get(
        OPEN_METEO_FORECAST_URL,
        params={
            "latitude": lat,
            "longitude": lon,
            "daily": [
                "precipitation_sum",
                "temperature_2m_mean",
                "relative_humidity_2m_mean",
            ],
            "hourly": [
                "soil_moisture_0_to_1cm",
                "soil_moisture_1_to_3cm",
                "soil_moisture_3_to_9cm",
            ],
            "past_days": 6,
            "forecast_days": 1,
            "timezone": "Asia/Kolkata",
        },
        timeout=6,
    )
    w_resp.raise_for_status()
    return w_resp.json()


def _fetch_fallback_weather(lat: float, lon: float) -> dict[str, Any]:
    """Build the same feature shape from MET Norway forecast + NASA POWER history."""
    met_resp = _HTTP_SESSION.get(
        MET_NO_LOCATIONFORECAST_URL,
        params={"lat": round(lat, 4), "lon": round(lon, 4)},
        headers={"User-Agent": "Jalkawach/1.0 (https://github.com/gaganravikumar2788-ui/Jalkawach)"},
        timeout=10,
    )
    met_resp.raise_for_status()
    met_data = met_resp.json()

    now_utc = datetime.now(timezone.utc)
    end_date = now_utc.date()
    start_date = end_date - timedelta(days=6)
    nasa_resp = _HTTP_SESSION.get(
        NASA_POWER_DAILY_URL,
        params={
            "parameters": "PRECTOTCORR,SFMC",
            "community": "AG",
            "latitude": lat,
            "longitude": lon,
            "start": start_date.strftime("%Y%m%d"),
            "end": end_date.strftime("%Y%m%d"),
            "format": "JSON",
        },
        timeout=12,
    )
    nasa_resp.raise_for_status()
    nasa_data = nasa_resp.json().get("properties", {}).get("parameter", {})

    points: list[tuple[datetime, dict[str, Any]]] = []
    for row in (met_data.get("properties", {}).get("timeseries") or []):
        try:
            stamp = datetime.fromisoformat(str(row["time"]).replace("Z", "+00:00"))
            points.append((stamp, row["data"]))
        except (KeyError, TypeError, ValueError):
            continue
    horizon_end = now_utc + timedelta(hours=24)
    forecast = [(stamp, data) for stamp, data in points if now_utc <= stamp <= horizon_end]
    if not forecast:
        raise ValueError("MET Norway returned no forecast points for the next 24 hours")

    temps, humidities = [], []
    precipitation = 0.0
    for _, data in forecast:
        details = (data.get("instant") or {}).get("details") or {}
        if details.get("air_temperature") is not None:
            temps.append(float(details["air_temperature"]))
        if details.get("relative_humidity") is not None:
            humidities.append(float(details["relative_humidity"]))
        next_hour = data.get("next_1_hours") or {}
        amount = (next_hour.get("details") or {}).get("precipitation_amount")
        if amount is not None:
            precipitation += float(amount)

    rain_by_date = nasa_data.get("PRECTOTCORR") or {}
    soil_by_date = nasa_data.get("SFMC") or {}
    valid_rain = [float(v) for v in rain_by_date.values() if v is not None and math.isfinite(float(v)) and 0 <= float(v) < 9000]
    valid_soil = [float(v) for v in soil_by_date.values() if v is not None and math.isfinite(float(v)) and 0 <= float(v) <= 1]
    if not temps or not humidities:
        raise ValueError("MET Norway returned no temperature/humidity forecast for the next 24 hours")

    return {
        "daily": {
            "time": [end_date.isoformat()],
            "precipitation_sum": [precipitation if any(
                ((data.get("next_1_hours") or {}).get("details") or {}).get("precipitation_amount") is not None
                for _, data in forecast
            ) else None],
            "temperature_2m_mean": [sum(temps) / len(temps)],
            "relative_humidity_2m_mean": [sum(humidities) / len(humidities)],
        },
        "hourly": {},
        "fallback_soil_moisture": sum(valid_soil) / len(valid_soil) if valid_soil else None,
        "fallback_precip_7d_sum": sum(valid_rain) if valid_rain else None,
    }


def _fetch_flood(lat: float, lon: float) -> dict[str, Any]:
    f_resp = _HTTP_SESSION.get(
        OPEN_METEO_FLOOD_URL,
        params={
            "latitude": lat,
            "longitude": lon,
            "daily": "river_discharge",
            "forecast_days": 1,
        },
        timeout=6,
    )
    f_resp.raise_for_status()
    return f_resp.json()


def fetch_live_prediction_features(lat: float, lon: float) -> dict[str, Any]:
    """Fetch strictly prediction-time (day t and past 6 days) features from Open-Meteo in parallel."""
    with ThreadPoolExecutor(max_workers=2) as pool:
        w_future = pool.submit(_fetch_weather, lat, lon)
        f_future = pool.submit(_fetch_flood, lat, lon)

        weather_source = "Open-Meteo Weather Forecast API (past_days=6, forecast_days=1)"
        weather_error = None
        try:
            w_data = w_future.result()
            primary_daily = w_data.get("daily") or {}
            primary_times = primary_daily.get("time") or []
            if not primary_times or any(not primary_daily.get(key) for key in (
                "precipitation_sum", "temperature_2m_mean", "relative_humidity_2m_mean"
            )):
                raise ValueError("Open-Meteo returned incomplete daily weather features")
            if _compute_today_soil_moisture_0_7cm(
                w_data.get("hourly") or {}, str(primary_times[-1])
            ) is None:
                raise ValueError("Open-Meteo returned no soil moisture values")
        except Exception as exc:
            weather_error = exc
            try:
                w_data = _fetch_fallback_weather(lat, lon)
                weather_source = "MET Norway Locationforecast (next 24h) + NASA POWER Daily (rain and soil moisture)"
            except Exception as fallback_exc:
                today = datetime.now(timezone.utc).date().isoformat()
                w_data = {
                    "daily": {
                        "time": [today],
                        "precipitation_sum": [None],
                        "temperature_2m_mean": [None],
                        "relative_humidity_2m_mean": [None],
                    },
                    "hourly": {},
                }
                weather_source = (
                    "Weather APIs unavailable; missing weather fields use the model's training-set medians "
                    f"(Open-Meteo: {weather_error}; fallback: {fallback_exc})"
                )

        try:
            f_data = f_future.result()
        except Exception:
            f_data = {"daily": {"river_discharge": []}}
            flood_source = "Open-Meteo Flood API unavailable"
        else:
            flood_source = "Open-Meteo Flood API / GloFAS (forecast_days=1)"

    daily_w = w_data.get("daily") or {}
    hourly_w = w_data.get("hourly") or {}
    daily_f = f_data.get("daily") or {}

    dates = daily_w.get("time") or []
    precip_series = daily_w.get("precipitation_sum") or []
    temp_series = daily_w.get("temperature_2m_mean") or []
    hum_series = daily_w.get("relative_humidity_2m_mean") or []
    discharge_series = daily_f.get("river_discharge") or []

    if not dates or not precip_series or not temp_series or not hum_series:
        raise EnvironmentalDataError(
            "Open-Meteo Weather API returned incomplete daily arrays.",
            missing_fields=["daily_weather"],
            status_code=422,
        )

    today_str = str(dates[-1])
    precip_today = precip_series[-1]
    temp_today = temp_series[-1]
    hum_today = hum_series[-1]

    valid_7d = [float(x) for x in precip_series[-7:] if x is not None]
    fallback_rain = w_data.get("fallback_precip_7d_sum")
    precip_7d_sum = fallback_rain if fallback_rain is not None else (
        round(sum(valid_7d), 3)
        if len(valid_7d) == len(precip_series[-7:]) and len(valid_7d) > 0
        else None
    )

    soil_moisture_today = w_data.get("fallback_soil_moisture")
    if soil_moisture_today is None:
        soil_moisture_today = _compute_today_soil_moisture_0_7cm(hourly_w, today_str)
    river_discharge_today = discharge_series[0] if discharge_series else None

    raw_features = {
        "precipitation_sum": float(precip_today) if precip_today is not None else None,
        "temperature_2m_mean": float(temp_today) if temp_today is not None else None,
        "relative_humidity_2m_mean": float(hum_today) if hum_today is not None else None,
        "soil_moisture_0_to_7cm_mean": soil_moisture_today,
        "river_discharge": float(river_discharge_today) if river_discharge_today is not None else None,
        "latitude": float(lat),
        "longitude": float(lon),
        "precip_7d_sum": precip_7d_sum,
    }

    # Keep the rainfall/temperature/humidity signal grounded in current feeds.
    # Soil moisture and river discharge are often unavailable at urban GPS
    # coordinates (including locations outside the GloFAS grid); the trained
    # pipeline already includes a median imputer fit on the training split.
    # Allow only those two inputs to be imputed and return their names so the
    # UI never presents an imputed value as a live observation.
    required_live_features = (
        "precipitation_sum",
        "temperature_2m_mean",
        "relative_humidity_2m_mean",
        "precip_7d_sum",
    )
    missing_live = [key for key in required_live_features if raw_features[key] is None]
    if missing_live:
        raise EnvironmentalDataError(
            "Live flood inputs are incomplete; no model score was produced.",
            missing_fields=missing_live,
            status_code=503,
        )

    imputed_fields = [
        key
        for key in ("soil_moisture_0_to_7cm_mean", "river_discharge")
        if raw_features[key] is None
    ]

    return {
        "features": raw_features,
        "observation_date": today_str,
        "imputed_fields": imputed_fields,
        "sources": {
            "weather": weather_source,
            "flood": flood_source,
        },
    }


def predict_flood_risk_24h(
    lat: float,
    lon: float,
    location_name: str | None = None,
    state: str | None = None,
    district: str | None = None,
    include_location_lookup: bool = True,
) -> dict[str, Any]:
    """Run 24-hour flood risk prediction for (lat, lon) using the saved Random Forest pipeline."""
    cache_key = (round(lat, 2), round(lon, 2))
    cached = _PREDICTION_CACHE.get(cache_key)
    base_result: dict[str, Any] | None = None

    if cached is not None:
        cached_at, cached_payload = cached
        if (time.monotonic() - cached_at) < _CACHE_TTL_SECONDS:
            base_result = {
                **cached_payload,
                "latitude": lat,
                "longitude": lon,
                "prediction_timestamp": datetime.now(timezone.utc).isoformat(),
            }

    if base_result is None:
        artifact = load_flood_model()
        pipeline = artifact["pipeline"]
        feature_columns: list[str] = artifact["feature_columns"]

        # Fetch environmental data and official advisories concurrently for speed
        with ThreadPoolExecutor(max_workers=2) as pool:
            env_future = pool.submit(fetch_live_prediction_features, lat, lon)
            adv_future = pool.submit(fetch_official_ndma_advisories, state, district)
            env = env_future.result()
            pre_advisories = adv_future.result()

        features = env["features"]

        model_values = [
            float("nan") if features[col] is None else features[col]
            for col in feature_columns
        ]
        X_df = pd.DataFrame([model_values], columns=feature_columns)
        prob_flood = float(pipeline.predict_proba(X_df)[0, 1])
        risk_score = round(prob_flood * 100.0, 2)
        risk_category = categorize_risk(risk_score)
        coverage = check_training_coverage(lat, lon)

        base_result = {
            "latitude": lat,
            "longitude": lon,
            "flood_risk_score": risk_score,
            "flood_probability": round(prob_flood, 4),
            "risk_category": risk_category,
            "prediction_timestamp": datetime.now(timezone.utc).isoformat(),
            "observation_date": env["observation_date"],
            "forecast_horizon": "24 hours (next day)",
            "estimate_type": "unofficial_model_estimate",
            "training_coverage": coverage,
            "data_availability_status": {
                "available": True,
                "missing_fields": [],
                "imputed_fields": env["imputed_fields"],
                "sources": env["sources"],
            },
            "features_used": features,
            "prototype_disclaimer": PROTOTYPE_DISCLAIMER,
        }
        _PREDICTION_CACHE[cache_key] = (time.monotonic(), base_result)
    else:
        pre_advisories = None

    # Resolve location metadata without overwriting with another city
    if location_name and state:
        loc_meta = {
            "name": location_name,
            "city": location_name,
            "district": district or location_name,
            "state": state,
            "resolved": True,
        }
    elif include_location_lookup:
        loc_meta = reverse_geocode_india(lat, lon)
    else:
        loc_meta = {
            "name": location_name or f"{lat:.4f}, {lon:.4f}",
            "city": location_name or "",
            "district": district or "",
            "state": state or "",
            "resolved": False,
        }

    advisory_data = pre_advisories if (pre_advisories is not None and (state or district)) else fetch_official_ndma_advisories(
        state=loc_meta.get("state") or state,
        district=loc_meta.get("district") or district,
    )

    return {
        **base_result,
        "location": loc_meta,
        "official_advisories": advisory_data,
    }


def predict_multiple_locations(locations: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Run live 24h predictions concurrently for multiple locations. Never invents data."""

    def _run_one(loc: dict[str, Any]) -> dict[str, Any]:
        name = str(loc.get("name") or "")
        state = str(loc.get("state") or "")
        district = str(loc.get("district") or "")
        try:
            lat = float(loc["latitude"])
            lon = float(loc["longitude"])
            res = predict_flood_risk_24h(
                lat,
                lon,
                location_name=name or None,
                state=state or None,
                district=district or None,
                include_location_lookup=not bool(name and state),
            )
            return {
                **res,
                "id": loc.get("id"),
                "is_favorite": bool(loc.get("is_favorite", False)),
            }
        except (KeyError, TypeError, ValueError):
            return {
                "id": loc.get("id"),
                "location": {"name": name or "Unknown", "state": state, "district": district},
                "data_availability_status": {"available": False, "missing_fields": ["latitude", "longitude"]},
                "error": "Invalid coordinates.",
            }
        except EnvironmentalDataError as exc:
            return {
                "id": loc.get("id"),
                "latitude": loc.get("latitude"),
                "longitude": loc.get("longitude"),
                "location": {"name": name, "state": state, "district": district},
                "data_availability_status": {"available": False, "missing_fields": exc.missing_fields},
                "error": str(exc),
            }
        except ModelLoadError as exc:
            return {
                "id": loc.get("id"),
                "location": {"name": name, "state": state, "district": district},
                "data_availability_status": {"available": False, "missing_fields": []},
                "error": str(exc),
            }

    with ThreadPoolExecutor(max_workers=min(6, max(1, len(locations)))) as pool:
        return list(pool.map(_run_one, locations))
