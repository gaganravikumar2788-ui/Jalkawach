from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework import status
from django.shortcuts import get_object_or_404
from django.db.models import Q

from .models import (
    MonitoringLocation,
    WeatherReport,
    FloodRiskReport,
    EmergencyAlert,
    DisasterMonitor,
    Shelter,
    EmergencyContact,
    SavedLocation,
)
from .serializers import (
    MonitoringLocationSerializer,
    WeatherReportSerializer,
    FloodRiskReportSerializer,
    EmergencyAlertSerializer,
    DisasterMonitorSerializer,
    ShelterSerializer,
    EmergencyContactSerializer,
)

from django.conf import settings
from django.utils import timezone
from .ml_service import (
    EnvironmentalDataError,
    INDIAN_STATES_AND_UTS,
    FLOOD_PRONE_REGIONS_CATALOG,
    ModelLoadError,
    PROTOTYPE_DISCLAIMER,
    fetch_official_ndma_advisories,
    fetch_indian_villages,
    predict_flood_risk_24h,
    predict_multiple_locations,
    reverse_geocode_india,
    search_india_locations,
)
from .cwc_forecast_service import fetch_cwc_station_forecasts

# ---------------------------------------------------------------------------
# API Health Check & Info
# ---------------------------------------------------------------------------
class HealthCheckView(APIView):
    def get(self, request):
        return Response({
            'status': 'healthy',
            'service': 'Jalkawach Django Backend API',
            'version': '1.0.0',
            'api_key_configured': bool(getattr(settings, 'LIVE_API_KEY', None)),
            'api_key_masked': 'configured-via-env' if getattr(settings, 'LIVE_API_KEY', None) else None,
            'endpoints': [
                '/api/v1/weather/<location_id>/',
                '/api/v1/flood-risk/<location_id>/',
                '/api/v1/alerts/?location_id=<id>',
                '/api/v1/disasters/monitor/',
                '/api/v1/shelters/?location_id=<id>',
                '/api/v1/contacts/',
                '/api/v1/locations/',
            ]
        })


# ---------------------------------------------------------------------------
# Locations View
# ---------------------------------------------------------------------------
class LocationListView(APIView):
    def get(self, request):
        locations = MonitoringLocation.objects.all()
        serializer = MonitoringLocationSerializer(locations, many=True)
        return Response(serializer.data)


# ---------------------------------------------------------------------------
# Weather Endpoint
# GET /api/v1/weather/<location_id>/
# ---------------------------------------------------------------------------
class WeatherDetailView(APIView):
    def get(self, request, location_id):
        # Allow case-insensitive or exact lookup
        location = MonitoringLocation.objects.filter(
            Q(location_id__iexact=location_id) | Q(location_id__icontains=location_id)
        ).first()

        if not location:
            # Fallback to first available or 404
            location = MonitoringLocation.objects.first()

        if not location:
            return Response(
                {'error': f'Location {location_id} not found and database has no locations.'},
                status=status.HTTP_404_NOT_FOUND
            )

        weather = (
            WeatherReport.objects.select_related('location', 'heavy_rainfall_warning')
            .prefetch_related('hourly_forecast', 'seven_day_forecast')
            .filter(location=location)
            .first()
        )
        if not weather:
            weather = (
                WeatherReport.objects.select_related('location', 'heavy_rainfall_warning')
                .prefetch_related('hourly_forecast', 'seven_day_forecast')
                .first()
            )

        if not weather:
            return Response(
                {'error': f'Weather report not found for {location.name}'},
                status=status.HTTP_404_NOT_FOUND
            )

        serializer = WeatherReportSerializer(weather)
        data = dict(serializer.data)
        
        # Check for API Key in query parameter or headers
        provided_key = request.query_params.get('api_key') or request.headers.get('x-api-key')
        auth_header = request.headers.get('Authorization', '')
        if not provided_key and auth_header.startswith('Bearer '):
            provided_key = auth_header.split(' ', 1)[1].strip()

        configured_key = getattr(settings, 'LIVE_API_KEY', None)
        data['api_key_authenticated'] = bool(provided_key and configured_key and provided_key == configured_key)
        return Response(data)


# ---------------------------------------------------------------------------
# Flood Risk Endpoint
# GET /api/v1/flood-risk/<location_id>/
# ---------------------------------------------------------------------------
class FloodRiskDetailView(APIView):
    def get(self, request, location_id):
        location = MonitoringLocation.objects.filter(
            Q(location_id__iexact=location_id) | Q(location_id__icontains=location_id)
        ).first()

        if not location:
            location = MonitoringLocation.objects.first()

        if not location:
            return Response(
                {'error': f'Location {location_id} not found and database has no locations.'},
                status=status.HTTP_404_NOT_FOUND
            )

        flood_risk = (
            FloodRiskReport.objects.select_related('location', 'river_gauge')
            .filter(location=location)
            .first()
        )
        if not flood_risk:
            flood_risk = (
                FloodRiskReport.objects.select_related('location', 'river_gauge')
                .first()
            )

        if not flood_risk:
            return Response(
                {'error': f'Flood risk report not found for {location.name}'},
                status=status.HTTP_404_NOT_FOUND
            )

        serializer = FloodRiskReportSerializer(flood_risk)
        return Response(serializer.data)


# ---------------------------------------------------------------------------
# Emergency Alerts Endpoint
# GET /api/v1/alerts/  (?location_id=xyz)
# ---------------------------------------------------------------------------
class EmergencyAlertListView(APIView):
    def get(self, request):
        location_id = request.query_params.get('location_id')
        queryset = EmergencyAlert.objects.prefetch_related('update_history').all().order_by('-issued_at')

        if location_id:
            filtered = queryset.filter(
                Q(related_location__location_id__iexact=location_id) |
                Q(affected_location__icontains=location_id) |
                Q(affected_district__icontains=location_id)
            )
            if filtered.exists():
                queryset = filtered

        serializer = EmergencyAlertSerializer(queryset, many=True)
        return Response(serializer.data)


# ---------------------------------------------------------------------------
# Multi-Disaster Monitor Endpoint
# GET /api/v1/disasters/monitor/
# ---------------------------------------------------------------------------
class DisasterMonitorListView(APIView):
    def get(self, request):
        monitors = DisasterMonitor.objects.all()
        serializer = DisasterMonitorSerializer(monitors, many=True)
        return Response(serializer.data)


# ---------------------------------------------------------------------------
# Shelters Endpoint
# GET /api/v1/shelters/  (?location_id=xyz)
# ---------------------------------------------------------------------------
class ShelterListView(APIView):
    def get(self, request):
        location_id = request.query_params.get('location_id')
        queryset = Shelter.objects.all()

        if location_id:
            filtered = queryset.filter(
                Q(location__location_id__iexact=location_id) |
                Q(district__icontains=location_id) |
                Q(address__icontains=location_id)
            )
            if filtered.exists():
                queryset = filtered

        serializer = ShelterSerializer(queryset, many=True)
        return Response(serializer.data)


# ---------------------------------------------------------------------------
# Emergency Contacts Endpoint
# GET /api/v1/contacts/
# ---------------------------------------------------------------------------
class EmergencyContactListView(APIView):
    def get(self, request):
        contacts = EmergencyContact.objects.all()
        serializer = EmergencyContactSerializer(contacts, many=True)
        return Response(serializer.data)


# ---------------------------------------------------------------------------
# Secured F1 Weather Radar Zones Endpoint (India Exclusive)
# GET /api/v1/map/f1-zones/
# ---------------------------------------------------------------------------
class F1RadarZonesView(APIView):
    def get(self, request):
        provided_key = (
            request.query_params.get('key')
            or request.query_params.get('password')
            or request.headers.get('x-radar-key')
            or request.headers.get('x-api-key')
        )
        auth_header = request.headers.get('Authorization', '')
        if not provided_key and auth_header.startswith('Bearer '):
            provided_key = auth_header.split(' ', 1)[1].strip()

        required_key = getattr(settings, 'SECURE_RADAR_ACCESS_KEY', None)
        fallback_live_key = getattr(settings, 'LIVE_API_KEY', None)

        if not provided_key or (provided_key != required_key and provided_key != fallback_live_key):
            return Response(
                {
                    'error': 'Access Denied: Protected F1 Telemetry Stream',
                    'message': 'Valid authorization password or key required to stream live India weather radar sectors.',
                    'status': '401_UNAUTHORIZED'
                },
                status=status.HTTP_401_UNAUTHORIZED
            )

        data = {
            'status': 'authenticated',
            'secured_stream': True,
            'country_focus': 'India (Subcontinent Exclusive)',
            'geo_bounds': {
                'min_latitude': 6.5,
                'max_latitude': 37.5,
                'min_longitude': 68.0,
                'max_longitude': 97.5,
            },
            'red_zones_count': 3,
            'blue_zones_count': 4,
            'f1_red_zones': [
                {
                    'id': 'f1_red_patna',
                    'title': 'Ganga Basin - Patna Sector',
                    'severity': 'DANGEROUS (RED FLAG)',
                    'color_hex': '#E10600',
                    'latitude': 25.5941,
                    'longitude': 85.1376,
                    'rainfall_rate_mmh': 38.5,
                    'wind_speed_kmh': 42.0,
                    'threat_level': 'High Inundation & Flash Flood Threat',
                    'radar_radius_km': 35.0,
                },
                {
                    'id': 'f1_red_guwahati',
                    'title': 'Brahmaputra Valley - Guwahati Sector',
                    'severity': 'DANGEROUS (RED FLAG)',
                    'color_hex': '#E10600',
                    'latitude': 26.1445,
                    'longitude': 91.7362,
                    'rainfall_rate_mmh': 44.0,
                    'wind_speed_kmh': 48.0,
                    'threat_level': 'Severe Riverbank Overflow & Breaches',
                    'radar_radius_km': 40.0,
                },
                {
                    'id': 'f1_red_cuttack',
                    'title': 'Mahanadi Delta - Cuttack Sector',
                    'severity': 'DANGEROUS (RED FLAG)',
                    'color_hex': '#E10600',
                    'latitude': 20.4625,
                    'longitude': 85.8828,
                    'rainfall_rate_mmh': 29.0,
                    'wind_speed_kmh': 36.0,
                    'threat_level': 'Hirakud Discharge & Tidal Inundation',
                    'radar_radius_km': 30.0,
                },
            ],
            'f1_blue_zones': [
                {
                    'id': 'f1_blue_srinagar',
                    'title': 'Jhelum Basin - Srinagar Sector',
                    'severity': 'INTERMEDIATE (BLUE/DAMP)',
                    'color_hex': '#0090FF',
                    'latitude': 34.0837,
                    'longitude': 74.7973,
                    'rainfall_rate_mmh': 11.5,
                    'wind_speed_kmh': 18.0,
                    'threat_level': 'Steady Snowmelt & Moderate Showers',
                    'radar_radius_km': 25.0,
                },
                {
                    'id': 'f1_blue_mumbai',
                    'title': 'Mithi River - Mumbai Sector',
                    'severity': 'INTERMEDIATE (BLUE/DAMP)',
                    'color_hex': '#0090FF',
                    'latitude': 19.0760,
                    'longitude': 72.8777,
                    'rainfall_rate_mmh': 14.0,
                    'wind_speed_kmh': 26.0,
                    'threat_level': 'High Tide Pumping Operational',
                    'radar_radius_km': 22.0,
                },
                {
                    'id': 'f1_blue_vijayawada',
                    'title': 'Krishna Basin - Vijayawada Sector',
                    'severity': 'INTERMEDIATE (BLUE/DAMP)',
                    'color_hex': '#0090FF',
                    'latitude': 16.5062,
                    'longitude': 80.6480,
                    'rainfall_rate_mmh': 9.2,
                    'wind_speed_kmh': 20.0,
                    'threat_level': 'Moderate Upstream Barrage Inflow',
                    'radar_radius_km': 22.0,
                },
                {
                    'id': 'f1_blue_bengaluru',
                    'title': 'South Pennar - Bengaluru Sector',
                    'severity': 'INTERMEDIATE (BLUE/DAMP)',
                    'color_hex': '#0090FF',
                    'latitude': 12.9716,
                    'longitude': 77.5946,
                    'rainfall_rate_mmh': 8.5,
                    'wind_speed_kmh': 16.0,
                    'threat_level': 'Urban Stormwater Runoff Monitored',
                    'radar_radius_km': 20.0,
                },
            ],
            'timestamp': timezone.now().isoformat(),
        }
        return Response(data)


# ---------------------------------------------------------------------------
# ML 24-Hour Flood Risk Prediction Endpoint
# POST /api/predict-flood/
# ---------------------------------------------------------------------------
class FloodPredictView(APIView):
    def post(self, request):
        lat_raw = request.data.get('latitude')
        lon_raw = request.data.get('longitude')

        if lat_raw is None or lon_raw is None:
            return Response(
                {
                    'error': "Both 'latitude' and 'longitude' are required in the JSON request body.",
                    'data_availability_status': {'available': False, 'missing_fields': ['latitude', 'longitude']},
                    'prototype_disclaimer': PROTOTYPE_DISCLAIMER,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            lat = float(lat_raw)
            lon = float(lon_raw)
        except (TypeError, ValueError):
            return Response(
                {
                    'error': "'latitude' and 'longitude' must be valid numeric coordinates.",
                    'data_availability_status': {'available': False, 'missing_fields': []},
                    'prototype_disclaimer': PROTOTYPE_DISCLAIMER,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
            return Response(
                {
                    'error': "'latitude' must be between -90 and 90, and 'longitude' between -180 and 180.",
                    'data_availability_status': {'available': False, 'missing_fields': []},
                    'prototype_disclaimer': PROTOTYPE_DISCLAIMER,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            name = request.data.get('name')
            state = request.data.get('state')
            district = request.data.get('district')
            result = predict_flood_risk_24h(
                lat,
                lon,
                location_name=str(name) if name else None,
                state=str(state) if state else None,
                district=str(district) if district else None,
            )
            return Response(result, status=status.HTTP_200_OK)
        except ModelLoadError as exc:
            return Response(
                {
                    'error': str(exc),
                    'data_availability_status': {'available': False, 'missing_fields': []},
                    'prototype_disclaimer': PROTOTYPE_DISCLAIMER,
                },
                status=status.HTTP_500_INTERNAL_SERVER_ERROR,
            )
        except EnvironmentalDataError as exc:
            return Response(
                {
                    'error': str(exc),
                    'data_availability_status': {
                        'available': False,
                        'missing_fields': exc.missing_fields,
                    },
                    'prototype_disclaimer': PROTOTYPE_DISCLAIMER,
                },
                status=exc.status_code,
            )


class GeocodeSearchView(APIView):
    def get(self, request):
        q = (request.query_params.get('q') or '').strip()
        if len(q) < 2:
            return Response(
                {'error': "Query parameter 'q' must be at least 2 characters.", 'results': []},
                status=status.HTTP_400_BAD_REQUEST,
            )
        return Response(search_india_locations(q))


class ReverseGeocodeView(APIView):
    def get(self, request):
        try:
            lat = float(request.query_params.get('lat', ''))
            lon = float(request.query_params.get('lon', ''))
        except ValueError:
            return Response(
                {'error': "Valid 'lat' and 'lon' query parameters are required."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
            return Response(
                {'error': "'lat' must be in [-90, 90] and 'lon' in [-180, 180]."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        return Response(reverse_geocode_india(lat, lon))


class FloodProneRegionsView(APIView):
    def get(self, request):
        state_filter = (request.query_params.get('state') or '').strip().lower()
        regions = FLOOD_PRONE_REGIONS_CATALOG
        if state_filter:
            regions = [r for r in regions if r['state'].lower() == state_filter]
        states = INDIAN_STATES_AND_UTS
        return Response({'states': states, 'regions': regions})


class VillageDirectoryView(APIView):
    def get(self, request):
        state = (request.query_params.get('state') or '').strip()
        if not state:
            return Response({'error': "Query parameter 'state' is required."}, status=status.HTTP_400_BAD_REQUEST)
        try:
            villages = fetch_indian_villages(state)
        except ValueError as exc:
            return Response({'error': str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        except Exception as exc:
            return Response(
                {'error': f'Village directory is temporarily unavailable: {exc}', 'villages': []},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        source = villages[0].get('source', 'Village directory') if villages else 'Village directory'
        return Response({'state': state, 'count': len(villages), 'source': source, 'villages': villages})


class PredictMultipleView(APIView):
    def post(self, request):
        locations = request.data.get('locations')
        if not isinstance(locations, list) or not locations:
            return Response(
                {'error': "'locations' must be a non-empty list of location objects."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if len(locations) > 20:
            return Response(
                {'error': 'Maximum 20 locations per batch request.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        results = predict_multiple_locations(locations)
        return Response(
            {
                'results': results,
                'count': len(results),
                'prototype_disclaimer': PROTOTYPE_DISCLAIMER,
            }
        )


def _serialize_saved_location(obj: SavedLocation) -> dict:
    return {
        'id': obj.id,
        'name': obj.name,
        'district': obj.district,
        'state': obj.state,
        'latitude': obj.latitude,
        'longitude': obj.longitude,
        'is_favorite': obj.is_favorite,
        'created_at': obj.created_at.isoformat(),
    }


class SavedLocationListCreateView(APIView):
    def get(self, request):
        if not SavedLocation.objects.exists():
            # Seed 3 representative default monitored locations on first use
            SavedLocation.objects.bulk_create([
                SavedLocation(name='Patna', district='Patna', state='Bihar', latitude=25.5941, longitude=85.1376, is_favorite=True),
                SavedLocation(name='Guwahati', district='Kamrup Metro', state='Assam', latitude=26.1445, longitude=91.7362, is_favorite=True),
                SavedLocation(name='Wayanad', district='Wayanad', state='Kerala', latitude=11.6854, longitude=76.1320, is_favorite=False),
            ])
        items = SavedLocation.objects.all()
        return Response({'locations': [_serialize_saved_location(x) for x in items]})

    def post(self, request):
        name = (request.data.get('name') or '').strip()
        district = (request.data.get('district') or '').strip()
        state = (request.data.get('state') or '').strip()
        is_fav = bool(request.data.get('is_favorite', False))
        try:
            lat = float(request.data.get('latitude'))
            lon = float(request.data.get('longitude'))
        except (TypeError, ValueError):
            return Response(
                {'error': "Valid numeric 'latitude' and 'longitude' are required."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if not name:
            name = f"{lat:.4f}, {lon:.4f}"
        existing = SavedLocation.objects.filter(
            latitude__range=(lat - 0.01, lat + 0.01),
            longitude__range=(lon - 0.01, lon + 0.01),
        ).first()
        if existing:
            return Response(_serialize_saved_location(existing), status=status.HTTP_200_OK)
        obj = SavedLocation.objects.create(
            name=name,
            district=district,
            state=state,
            latitude=lat,
            longitude=lon,
            is_favorite=is_fav,
        )
        return Response(_serialize_saved_location(obj), status=status.HTTP_201_CREATED)


class SavedLocationDetailView(APIView):
    def patch(self, request, pk: int):
        obj = get_object_or_404(SavedLocation, pk=pk)
        if 'is_favorite' in request.data:
            obj.is_favorite = bool(request.data['is_favorite'])
        if 'name' in request.data and str(request.data['name']).strip():
            obj.name = str(request.data['name']).strip()
        obj.save()
        return Response(_serialize_saved_location(obj))

    def delete(self, request, pk: int):
        obj = get_object_or_404(SavedLocation, pk=pk)
        obj.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class OfficialAdvisoriesView(APIView):
    def get(self, request):
        state = request.query_params.get('state')
        district = request.query_params.get('district')
        return Response(fetch_official_ndma_advisories(state=state, district=district))


class CwcForecastView(APIView):
    """Retrieve CWC station forecasts matching a district/state or GPS point."""

    def get(self, request):
        state = (request.query_params.get('state') or '').strip()
        district = (request.query_params.get('district') or '').strip()
        lat_raw = request.query_params.get('latitude')
        lon_raw = request.query_params.get('longitude')
        if (lat_raw is None) != (lon_raw is None):
            return Response(
                {'available': False, 'error': 'Provide both latitude and longitude.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if lat_raw is not None and (not state or not district):
            try:
                lat, lon = float(lat_raw), float(lon_raw)
            except (TypeError, ValueError):
                return Response({'available': False, 'error': 'Coordinates must be numeric.'}, status=status.HTTP_400_BAD_REQUEST)
            if not (-90 <= lat <= 90 and -180 <= lon <= 180):
                return Response({'available': False, 'error': 'Coordinates are out of range.'}, status=status.HTTP_400_BAD_REQUEST)
            location = reverse_geocode_india(lat, lon)
            state = state or location.get('state', '')
            district = district or location.get('district', '')
        try:
            return Response(fetch_cwc_station_forecasts(state=state, district=district))
        except Exception as exc:
            return Response(
                {
                    'available': False,
                    'source': 'Central Water Commission (CWC)',
                    'source_url': 'https://aff.india-water.gov.in/table.php',
                    'error': f'Could not retrieve current CWC station forecasts ({type(exc).__name__}).',
                    'stations': [],
                },
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
