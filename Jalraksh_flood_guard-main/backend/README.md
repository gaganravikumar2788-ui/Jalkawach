# Jalkawach - Django REST API Backend

This is the production-ready Django REST Framework backend designed for the **Jalkawach** Flutter application (Flood Preparedness & Emergency Alerts for India).

---

## 🚀 Quick Start

### 1. Activate Virtual Environment
```bash
# Windows
.\venv\Scripts\activate

# macOS / Linux
source venv/bin/activate
```

### 2. Install Requirements
```bash
pip install -r requirements.txt
```
*(Dependencies: `django`, `djangorestframework`, `django-cors-headers`)*

### 3. Run Migrations
```bash
python manage.py makemigrations api
python manage.py migrate
```

### 4. Seed Initial Data (Prepopulated with River Basins & Hotspots)
```bash
python manage.py seed_data
```

### 5. Create Admin Superuser (Optional, to access `/admin/`)
```bash
python manage.py createsuperuser
```

### 6. Start the Server
```bash
python manage.py runserver 0.0.0.0:8000
```
> The API will be available at: `http://localhost:8000/api/v1/`  
> For Android Emulator, access via: `http://10.0.2.2:8000/api/v1/`

---

## 📡 API Endpoints (Matching Flutter Frontend)

| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/api/v1/` | Backend health check and route manifest |
| `GET` | `/api/v1/locations/` | Supported flood hotspots (Patna, Guwahati, Cuttack, etc.) |
| `GET` | `/api/v1/weather/<location_id>/` | Live IMD weather, hourly forecast & heavy rainfall warnings |
| `GET` | `/api/v1/flood-risk/<location_id>/` | ML hydrology risk score, CWC river gauge & uncertainty metrics |
| `GET` | `/api/cwc-forecasts/?latitude=<lat>&longitude=<lon>` | Structured CWC station forecast retrieval (current category, thresholds, and seven-day water levels) |
| `GET` | `/api/v1/alerts/` | Active emergency alerts (Filter by `?location_id=<id>`) |
| `GET` | `/api/v1/disasters/monitor/` | Multi-disaster monitoring matrix (Cyclones, Earthquakes, etc.) |
| `GET` | `/api/v1/shelters/` | Verified relief shelters (Filter by `?location_id=<id>`) |
| `GET` | `/api/v1/contacts/` | Official 24x7 disaster helplines (NDRF, SDMA, DEOC, 112) |
| `GET/POST`| `/admin/` | Django Administration panel to manage all data |
