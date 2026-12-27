from django.urls import path, re_path
from .views import (
    HealthCheckView,
    LocationListView,
    WeatherDetailView,
    FloodRiskDetailView,
    EmergencyAlertListView,
    DisasterMonitorListView,
    ShelterListView,
    EmergencyContactListView,
    F1RadarZonesView,
    FloodPredictView,
    GeocodeSearchView,
    ReverseGeocodeView,
    FloodProneRegionsView,
    VillageDirectoryView,
    PredictMultipleView,
    SavedLocationListCreateView,
    SavedLocationDetailView,
    OfficialAdvisoriesView,
    CwcForecastView,
)

urlpatterns = [
    # Health check
    path('', HealthCheckView.as_view(), name='health-check-root'),
    path('health/', HealthCheckView.as_view(), name='health-check'),
    re_path(r'^health$', HealthCheckView.as_view(), name='health-check-noslash'),

    # F1 Weather Radar Zones (Password / Key Secured)
    path('map/f1-zones/', F1RadarZonesView.as_view(), name='f1-radar-zones'),
    re_path(r'^map/f1-zones$', F1RadarZonesView.as_view(), name='f1-radar-zones-noslash'),
    
    # Predefined / saved locations
    path('locations/', LocationListView.as_view(), name='locations-list'),

    # Weather (with or without trailing slash)
    path('weather/<str:location_id>/', WeatherDetailView.as_view(), name='weather-detail'),
    re_path(r'^weather/(?P<location_id>[^/]+)$', WeatherDetailView.as_view(), name='weather-detail-noslash'),

    # Flood Risk ML model endpoint (with or without trailing slash)
    path('flood-risk/<str:location_id>/', FloodRiskDetailView.as_view(), name='flood-risk-detail'),
    re_path(r'^flood-risk/(?P<location_id>[^/]+)$', FloodRiskDetailView.as_view(), name='flood-risk-detail-noslash'),

    # Emergency Alerts (with or without trailing slash)
    path('alerts/', EmergencyAlertListView.as_view(), name='alerts-list'),
    re_path(r'^alerts$', EmergencyAlertListView.as_view(), name='alerts-list-noslash'),

    # Disaster Monitoring
    path('disasters/monitor/', DisasterMonitorListView.as_view(), name='disasters-monitor'),
    re_path(r'^disasters/monitor$', DisasterMonitorListView.as_view(), name='disasters-monitor-noslash'),

    # Verified Shelters
    path('shelters/', ShelterListView.as_view(), name='shelters-list'),
    re_path(r'^shelters$', ShelterListView.as_view(), name='shelters-list-noslash'),

    # Emergency Contacts
    path('contacts/', EmergencyContactListView.as_view(), name='contacts-list'),
    re_path(r'^contacts$', EmergencyContactListView.as_view(), name='contacts-list-noslash'),

    # ML 24-Hour Flood Risk Prediction & Regional Monitoring
    path('predict-flood/', FloodPredictView.as_view(), name='predict-flood'),
    re_path(r'^predict-flood$', FloodPredictView.as_view(), name='predict-flood-noslash'),
    path('predict-multiple/', PredictMultipleView.as_view(), name='predict-multiple'),
    path('geocode/search/', GeocodeSearchView.as_view(), name='geocode-search'),
    path('geocode/reverse/', ReverseGeocodeView.as_view(), name='geocode-reverse'),
    path('regions/', FloodProneRegionsView.as_view(), name='flood-prone-regions'),
    path('villages/', VillageDirectoryView.as_view(), name='village-directory'),
    path('saved-locations/', SavedLocationListCreateView.as_view(), name='saved-locations'),
    path('saved-locations/<int:pk>/', SavedLocationDetailView.as_view(), name='saved-location-detail'),
    path('official-advisories/', OfficialAdvisoriesView.as_view(), name='official-advisories'),
    path('cwc-forecasts/', CwcForecastView.as_view(), name='cwc-forecasts'),
]
