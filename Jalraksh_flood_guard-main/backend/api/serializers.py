from rest_framework import serializers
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

# ---------------------------------------------------------------------------
# Location Serializer
# ---------------------------------------------------------------------------
class MonitoringLocationSerializer(serializers.ModelSerializer):
    id = serializers.CharField(source='location_id')
    isDefault = serializers.BooleanField(source='is_default')
    highRisk = serializers.BooleanField(source='high_risk')

    class Meta:
        model = MonitoringLocation
        fields = ['id', 'name', 'state', 'basin', 'latitude', 'longitude', 'isDefault', 'highRisk']


# ---------------------------------------------------------------------------
# Weather Serializers
# ---------------------------------------------------------------------------
class HeavyRainfallWarningSerializer(serializers.ModelSerializer):
    class Meta:
        model = HeavyRainfallWarning
        fields = ['is_active', 'warning_level', 'title', 'description', 'valid_until', 'issuing_agency']


class HourlyForecastSerializer(serializers.ModelSerializer):
    class Meta:
        model = HourlyForecast
        fields = ['time_label', 'temperature', 'rain_probability', 'rainfall_mm', 'condition', 'icon']


class DailyForecastSerializer(serializers.ModelSerializer):
    class Meta:
        model = DailyForecast
        fields = ['day', 'date', 'max_temp', 'min_temp', 'rain_probability', 'total_rainfall_mm', 'condition', 'summary']


class WeatherReportSerializer(serializers.ModelSerializer):
    location_id = serializers.CharField(source='location.location_id')
    location_name = serializers.CharField(source='location.name')
    heavy_rainfall_warning = HeavyRainfallWarningSerializer(read_only=True)
    hourly_forecast = HourlyForecastSerializer(many=True, read_only=True)
    seven_day_forecast = DailyForecastSerializer(many=True, read_only=True)
    last_updated = serializers.DateTimeField(format="%Y-%m-%dT%H:%M:%S")

    class Meta:
        model = WeatherReport
        fields = [
            'location_id',
            'location_name',
            'temperature',
            'feels_like',
            'humidity',
            'wind_speed',
            'rainfall_rate',
            'rainfall_last_24h',
            'condition',
            'condition_icon',
            'uv_index',
            'air_pressure',
            'heavy_rainfall_warning',
            'hourly_forecast',
            'seven_day_forecast',
            'data_source',
            'last_updated',
        ]


# ---------------------------------------------------------------------------
# Flood Risk Serializers
# ---------------------------------------------------------------------------
class RiverGaugeStationSerializer(serializers.ModelSerializer):
    class Meta:
        model = RiverGaugeStation
        fields = [
            'river_name',
            'station_name',
            'current_level_meters',
            'warning_level_meters',
            'danger_level_meters',
            'highest_flood_level_meters',
            'trend',
        ]


class FloodRiskReportSerializer(serializers.ModelSerializer):
    location_id = serializers.CharField(source='location.location_id')
    location_name = serializers.CharField(source='location.name')
    river_basin = serializers.CharField(source='location.basin')
    river_gauge = RiverGaugeStationSerializer(read_only=True)
    uncertainty = serializers.SerializerMethodField()
    last_updated = serializers.DateTimeField(format="%Y-%m-%dT%H:%M:%S")

    class Meta:
        model = FloodRiskReport
        fields = [
            'location_id',
            'location_name',
            'river_basin',
            'risk_level',
            'risk_score',
            'rainfall_24h_mm',
            'rainfall_48h_predicted_mm',
            'river_gauge',
            'soil_saturation_percent',
            'risk_explanation',
            'uncertainty',
            'is_demonstration_data',
            'data_source',
            'last_updated',
        ]

    def get_uncertainty(self, obj):
        return {
            'confidence_score': obj.confidence_score,
            'lower_bound_score': obj.lower_bound_score,
            'upper_bound_score': obj.upper_bound_score,
            'model_name': obj.model_name,
            'uncertainty_description': obj.uncertainty_description,
        }


# ---------------------------------------------------------------------------
# Emergency Alert Serializers
# ---------------------------------------------------------------------------
class AlertUpdateHistorySerializer(serializers.ModelSerializer):
    timestamp = serializers.DateTimeField(format="%Y-%m-%dT%H:%M:%S")

    class Meta:
        model = AlertUpdateHistory
        fields = ['timestamp', 'note', 'revised_severity']


class EmergencyAlertSerializer(serializers.ModelSerializer):
    id = serializers.CharField(source='alert_id')
    issued_at = serializers.DateTimeField(format="%Y-%m-%dT%H:%M:%S")
    valid_until = serializers.DateTimeField(format="%Y-%m-%dT%H:%M:%S", allow_null=True)
    update_history = AlertUpdateHistorySerializer(many=True, read_only=True)

    class Meta:
        model = EmergencyAlert
        fields = [
            'id',
            'title',
            'description',
            'severity',
            'affected_location',
            'affected_district',
            'state',
            'issued_at',
            'valid_until',
            'source',
            'is_official_government_warning',
            'recommended_safety_actions',
            'update_history',
            'is_urgent_evacuation',
        ]


# ---------------------------------------------------------------------------
# Multi-Disaster Monitor Serializer
# ---------------------------------------------------------------------------
class DisasterMonitorSerializer(serializers.ModelSerializer):
    last_checked = serializers.DateTimeField(format="%Y-%m-%dT%H:%M:%S")

    class Meta:
        model = DisasterMonitor
        fields = [
            'type',
            'severity',
            'has_active_verified_warning',
            'status_summary',
            'affected_regions',
            'safety_advisory',
            'reporting_agency',
            'last_checked',
        ]


# ---------------------------------------------------------------------------
# Shelter Serializer
# ---------------------------------------------------------------------------
class ShelterSerializer(serializers.ModelSerializer):
    id = serializers.CharField(source='shelter_id')

    class Meta:
        model = Shelter
        fields = [
            'id',
            'name',
            'address',
            'district',
            'state',
            'latitude',
            'longitude',
            'distance_km',
            'capacity_people',
            'current_occupancy',
            'is_verified_by_authority',
            'managing_authority',
            'contact_phone',
            'available_facilities',
            'is_accessible',
        ]


# ---------------------------------------------------------------------------
# Emergency Contact Serializer
# ---------------------------------------------------------------------------
class EmergencyContactSerializer(serializers.ModelSerializer):
    id = serializers.CharField(source='contact_id')

    class Meta:
        model = EmergencyContact
        fields = [
            'id',
            'title',
            'subtitle',
            'phone_number',
            'category',
            'is_official',
            'is_toll_free',
            'notes',
        ]
