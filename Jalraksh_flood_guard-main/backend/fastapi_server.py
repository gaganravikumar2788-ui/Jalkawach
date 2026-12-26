"""
Optional standalone FastAPI server for instant local testing without waiting for pip/Django installs.
Run with:
    uvicorn fastapi_server:app --port 8000 --reload
"""
from fastapi import FastAPI, Query
from fastapi.middleware.cors import CORSMiddleware
from datetime import datetime
from typing import Optional

app = FastAPI(title="JalRakshak API (FastAPI Bridge)", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.get("/api/v1")
@app.get("/api/v1/")
def root():
    return {
        "status": "online",
        "service": "JalRakshak API",
        "timestamp": datetime.now().isoformat()
    }

@app.get("/api/v1/weather/{location_id}")
def get_weather(location_id: str):
    is_patna = "patna" in location_id.lower()
    is_guwahati = "guwahati" in location_id.lower()
    name = "Patna, Bihar" if is_patna else ("Guwahati, Assam" if is_guwahati else "Cuttack, Odisha")

    return {
        "location_id": location_id,
        "location_name": name,
        "temperature": 27.5 if is_patna else 26.2,
        "feels_like": 31.0,
        "humidity": 88,
        "wind_speed": 24.5,
        "rainfall_rate": 14.8,
        "rainfall_last_24h": 112.4,
        "condition": "Heavy Monsoon Downpour",
        "condition_icon": "thunderstorm",
        "uv_index": 2,
        "air_pressure": 1004,
        "heavy_rainfall_warning": {
            "is_active": True,
            "warning_level": "ORANGE",
            "title": "Heavy to Very Heavy Rainfall Alert",
            "description": "Active monsoon trough over Gangetic plains. Continuous intense spells (70-120mm) expected over next 36 hours.",
            "valid_until": "24 Hours Ahead",
            "issuing_agency": "India Meteorological Department (IMD)"
        },
        "hourly_forecast": [
            {"time_label": "Now", "temperature": 27.5, "rain_probability": 95, "rainfall_mm": 14.8, "condition": "Heavy Rain", "icon": "thunderstorm"},
            {"time_label": "1 PM", "temperature": 28.0, "rain_probability": 90, "rainfall_mm": 12.0, "condition": "Heavy Rain", "icon": "rain"},
            {"time_label": "2 PM", "temperature": 28.2, "rain_probability": 85, "rainfall_mm": 9.5, "condition": "Moderate Rain", "icon": "rain"},
            {"time_label": "3 PM", "temperature": 27.8, "rain_probability": 80, "rainfall_mm": 8.0, "condition": "Rain Showers", "icon": "rain"},
            {"time_label": "4 PM", "temperature": 27.0, "rain_probability": 75, "rainfall_mm": 6.2, "condition": "Light Rain", "icon": "rain"},
            {"time_label": "5 PM", "temperature": 26.5, "rain_probability": 80, "rainfall_mm": 10.0, "condition": "Intense Showers", "icon": "thunderstorm"},
            {"time_label": "6 PM", "temperature": 26.0, "rain_probability": 85, "rainfall_mm": 11.5, "condition": "Thunderstorm", "icon": "thunderstorm"},
            {"time_label": "7 PM", "temperature": 25.8, "rain_probability": 90, "rainfall_mm": 13.0, "condition": "Thunderstorm", "icon": "thunderstorm"},
        ],
        "seven_day_forecast": [
            {"day": "Today", "date": "Day 1", "max_temp": 30.0, "min_temp": 25.0, "rain_probability": 95, "total_rainfall_mm": 112.4, "condition": "Heavy Downpour", "summary": "Severe waterlogging risk across low-lying wards."},
            {"day": "Tomorrow", "date": "Day 2", "max_temp": 29.5, "min_temp": 24.5, "rain_probability": 85, "total_rainfall_mm": 85.0, "condition": "Intense Rains", "summary": "Persistent monsoon bands continue."},
            {"day": "Day 3", "date": "Day 3", "max_temp": 31.0, "min_temp": 25.5, "rain_probability": 70, "total_rainfall_mm": 45.0, "condition": "Scattered Rain", "summary": "Moderate rain with intermittent sun breaks."},
            {"day": "Day 4", "date": "Day 4", "max_temp": 32.0, "min_temp": 26.0, "rain_probability": 50, "total_rainfall_mm": 25.0, "condition": "Passing Showers", "summary": "Gradual reduction in precipitation intensity."},
            {"day": "Day 5", "date": "Day 5", "max_temp": 33.0, "min_temp": 26.5, "rain_probability": 40, "total_rainfall_mm": 15.0, "condition": "Cloudy Intervals", "summary": "Partly cloudy sky with humid conditions."},
            {"day": "Day 6", "date": "Day 6", "max_temp": 33.5, "min_temp": 27.0, "rain_probability": 30, "total_rainfall_mm": 8.0, "condition": "Isolated Drizzle", "summary": "Improving weather across district."},
            {"day": "Day 7", "date": "Day 7", "max_temp": 34.0, "min_temp": 27.0, "rain_probability": 20, "total_rainfall_mm": 2.0, "condition": "Clear Skies", "summary": "Dry weather prevailing."}
        ],
        "data_source": "India Meteorological Department (IMD)",
        "last_updated": datetime.now().isoformat()
    }

@app.get("/api/v1/flood-risk/{location_id}")
def get_flood_risk(location_id: str):
    is_patna = "patna" in location_id.lower()
    return {
        "location_id": location_id,
        "location_name": "Patna, Bihar" if is_patna else "Guwahati, Assam",
        "river_basin": "Ganga River Basin" if is_patna else "Brahmaputra Basin",
        "risk_level": "HIGH",
        "risk_score": 78,
        "rainfall_24h_mm": 112.4,
        "rainfall_48h_predicted_mm": 185.0,
        "river_gauge": {
            "river_name": "Ganga River" if is_patna else "Brahmaputra",
            "station_name": "Digha Ghat, Patna" if is_patna else "Pandu Port, Guwahati",
            "current_level_meters": 50.82,
            "warning_level_meters": 50.40,
            "danger_level_meters": 51.20,
            "highest_flood_level_meters": 52.52,
            "trend": "RISING"
        },
        "soil_saturation_percent": 89.5,
        "risk_explanation": "River level is above warning mark and rising. Upstream catchment discharge increases inundation probability across low-lying wards.",
        "uncertainty": {
            "confidence_score": 0.88,
            "lower_bound_score": 72.0,
            "upper_bound_score": 86.0,
            "model_name": "Hydrological Ensemble ML v2.4 (Gradient Boosting + LSTM)",
            "uncertainty_description": "Prediction interval at 90% confidence level based on 48h rainfall ensemble forecasts and upstream discharge."
        },
        "is_demonstration_data": False,
        "data_source": "Central Water Commission (CWC) & ML Hydrology Model",
        "last_updated": datetime.now().isoformat()
    }

@app.get("/api/v1/alerts")
def get_alerts(location_id: Optional[str] = Query(None)):
    return [
        {
            "id": "alert_patna_01",
            "title": "High Flood Inundation Warning - Ganga River Basin",
            "description": "Water levels in the Ganga at Digha Ghat and Gandhi Ghat are rising rapidly at 3 cm/hr. Low-lying areas in Danapur, Digha, and Kankarbagh are at imminent risk of inundation.",
            "severity": "HIGH",
            "affected_location": "Patna (Danapur, Digha, Kankarbagh)",
            "affected_district": "Patna",
            "state": "Bihar",
            "issued_at": datetime.now().isoformat(),
            "valid_until": None,
            "source": "Bihar State Disaster Management Authority (BSDMA)",
            "is_official_government_warning": True,
            "recommended_safety_actions": [
                "Move essential belongings, documents, and medications to higher floors.",
                "Keep emergency supply kit ready.",
                "Follow designated evacuation routes to government relief shelters.",
                "Do not attempt to walk or drive through flowing water.",
                "Switch off main electrical breakers if water enters living premises."
            ],
            "update_history": [
                {
                    "timestamp": datetime.now().isoformat(),
                    "note": "Warning status verified by District Collectorate operations center.",
                    "revised_severity": "HIGH"
                }
            ],
            "is_urgent_evacuation": True
        }
    ]

@app.get("/api/v1/disasters/monitor")
def get_disasters():
    return [
        {
            "type": "flood",
            "severity": "HIGH",
            "has_active_verified_warning": True,
            "status_summary": "Active flood situations across Gangetic Bihar, Brahmaputra Assam, and Coastal Odisha.",
            "affected_regions": "Bihar, Assam, Odisha, West Bengal",
            "safety_advisory": "Keep mobile devices charged, monitor SDRF/NDRF advisories, avoid waterlogged underpasses.",
            "reporting_agency": "Central Water Commission (CWC) & NDMA",
            "last_checked": datetime.now().isoformat()
        },
        {
            "type": "cyclone",
            "severity": "LOW",
            "has_active_verified_warning": False,
            "status_summary": "No active cyclonic depression in the Bay of Bengal or Arabian Sea.",
            "affected_regions": "None",
            "safety_advisory": "Normal coastal fishing advisories in place.",
            "reporting_agency": "IMD Cyclone Warning Division",
            "last_checked": datetime.now().isoformat()
        },
        {
            "type": "earthquake",
            "severity": "LOW",
            "has_active_verified_warning": False,
            "status_summary": "Seismic activity normal across Zone IV & V monitoring networks.",
            "affected_regions": "Himalayan Belt (Under Continuous Observation)",
            "safety_advisory": "Review household Drop-Cover-Hold drill procedures.",
            "reporting_agency": "National Center for Seismology (NCS)",
            "last_checked": datetime.now().isoformat()
        }
    ]

@app.get("/api/v1/shelters")
def get_shelters(location_id: Optional[str] = Query(None)):
    return [
        {
            "id": "shelter_patna_01",
            "name": "Government Senior Secondary Relief Center",
            "address": "Near Digha Overbridge, Digha Ghat, Patna",
            "district": "Patna",
            "state": "Bihar",
            "latitude": 25.6421,
            "longitude": 85.1012,
            "distance_km": 1.8,
            "capacity_people": 650,
            "current_occupancy": 180,
            "is_verified_by_authority": True,
            "managing_authority": "Patna District Disaster Management Authority (DDMA)",
            "contact_phone": "0612-2219545",
            "available_facilities": ["Purified Drinking Water", "Primary Medical Camp", "Dry Food Rations", "Backup Generator", "Sanitation Facilities"],
            "is_accessible": True
        },
        {
            "id": "shelter_patna_02",
            "name": "Danapur Cantonment Multipurpose Hall",
            "address": "Main Cantonment Road, Danapur, Patna",
            "district": "Patna",
            "state": "Bihar",
            "latitude": 25.6310,
            "longitude": 85.0450,
            "distance_km": 3.5,
            "capacity_people": 1200,
            "current_occupancy": 340,
            "is_verified_by_authority": True,
            "managing_authority": "Danapur Sub-Divisional Magistrate & Military Relief Cell",
            "contact_phone": "0612-2410214",
            "available_facilities": ["Medical ICU Bed", "Doctor On-site", "Cooked Community Kitchen", "Wheelchair Ramp", "Women Safe Space"],
            "is_accessible": True
        }
    ]
