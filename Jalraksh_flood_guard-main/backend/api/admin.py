from django.contrib import admin
from .models import (
    MonitoringLocation,
    WeatherReport,
    HeavyRainfallWarning,
    HourlyForecast,
    DailyForecast,
    FloodRiskReport,
    RiverGaugeStation,
    EmergencyAlert,
    AlertUpdateHistory,
    DisasterMonitor,
    Shelter,
    EmergencyContact,
)

@admin.register(MonitoringLocation)
class MonitoringLocationAdmin(admin.ModelAdmin):
    list_display = ('location_id', 'name', 'state', 'basin', 'high_risk', 'is_default')
    search_fields = ('location_id', 'name', 'state', 'basin')
    list_filter = ('state', 'high_risk', 'is_default')


class HeavyRainfallWarningInline(admin.StackedInline):
    model = HeavyRainfallWarning
    can_delete = False


class HourlyForecastInline(admin.TabularInline):
    model = HourlyForecast
    extra = 1


class DailyForecastInline(admin.TabularInline):
    model = DailyForecast
    extra = 1


@admin.register(WeatherReport)
class WeatherReportAdmin(admin.ModelAdmin):
    list_display = ('location', 'temperature', 'humidity', 'rainfall_rate', 'rainfall_last_24h', 'condition', 'last_updated')
    inlines = [HeavyRainfallWarningInline, HourlyForecastInline, DailyForecastInline]


class RiverGaugeStationInline(admin.StackedInline):
    model = RiverGaugeStation
    can_delete = False


@admin.register(FloodRiskReport)
class FloodRiskReportAdmin(admin.ModelAdmin):
    list_display = ('location', 'risk_level', 'risk_score', 'rainfall_24h_mm', 'soil_saturation_percent', 'last_updated')
    list_filter = ('risk_level', 'is_demonstration_data')
    inlines = [RiverGaugeStationInline]


class AlertUpdateHistoryInline(admin.TabularInline):
    model = AlertUpdateHistory
    extra = 1


@admin.register(EmergencyAlert)
class EmergencyAlertAdmin(admin.ModelAdmin):
    list_display = ('alert_id', 'title', 'severity', 'affected_location', 'state', 'is_official_government_warning', 'issued_at')
    list_filter = ('severity', 'is_official_government_warning', 'is_urgent_evacuation', 'state')
    search_fields = ('alert_id', 'title', 'affected_location', 'affected_district')
    inlines = [AlertUpdateHistoryInline]


@admin.register(DisasterMonitor)
class DisasterMonitorAdmin(admin.ModelAdmin):
    list_display = ('type', 'severity', 'has_active_verified_warning', 'affected_regions', 'last_checked')
    list_filter = ('type', 'severity', 'has_active_verified_warning')


@admin.register(Shelter)
class ShelterAdmin(admin.ModelAdmin):
    list_display = ('shelter_id', 'name', 'district', 'state', 'capacity_people', 'current_occupancy', 'is_verified_by_authority')
    list_filter = ('state', 'district', 'is_verified_by_authority', 'is_accessible')
    search_fields = ('name', 'address', 'district')


@admin.register(EmergencyContact)
class EmergencyContactAdmin(admin.ModelAdmin):
    list_display = ('contact_id', 'title', 'phone_number', 'category', 'is_official', 'is_toll_free')
    list_filter = ('category', 'is_official', 'is_toll_free')
    search_fields = ('title', 'phone_number', 'subtitle')
