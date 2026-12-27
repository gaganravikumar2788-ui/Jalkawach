"""
URL configuration for jalrakshak_backend project.
"""
from django.contrib import admin
from django.conf import settings
from django.urls import path, include
from django.views.generic import RedirectView
from api.views import (
    FloodPredictView,
    PredictMultipleView,
    GeocodeSearchView,
    ReverseGeocodeView,
    FloodProneRegionsView,
    VillageDirectoryView,
    SavedLocationListCreateView,
    SavedLocationDetailView,
    OfficialAdvisoriesView,
    CwcForecastView,
)

urlpatterns = [
    path('', RedirectView.as_view(url=settings.FRONTEND_URL, permanent=False), name='frontend-home'),
    path('admin/', admin.site.urls),
    path('api/predict-flood/', FloodPredictView.as_view(), name='predict-flood-root'),
    path('api/predict-multiple/', PredictMultipleView.as_view(), name='predict-multiple-root'),
    path('api/geocode/search/', GeocodeSearchView.as_view(), name='geocode-search-root'),
    path('api/geocode/reverse/', ReverseGeocodeView.as_view(), name='geocode-reverse-root'),
    path('api/regions/', FloodProneRegionsView.as_view(), name='regions-root'),
    path('api/villages/', VillageDirectoryView.as_view(), name='village-directory-root'),
    path('api/saved-locations/', SavedLocationListCreateView.as_view(), name='saved-locations-root'),
    path('api/saved-locations/<int:pk>/', SavedLocationDetailView.as_view(), name='saved-location-detail-root'),
    path('api/official-advisories/', OfficialAdvisoriesView.as_view(), name='official-advisories-root'),
    path('api/cwc-forecasts/', CwcForecastView.as_view(), name='cwc-forecasts-root'),
    path('api/v1/', include('api.urls')),
]
