from django.db import models
from django.utils import timezone

# ---------------------------------------------------------------------------
# Location Model
# ---------------------------------------------------------------------------
class MonitoringLocation(models.Model):
    location_id = models.CharField(max_length=100, unique=True, primary_key=True)
    name = models.CharField(max_length=200)
    state = models.CharField(max_length=100)
    basin = models.CharField(max_length=200)
    latitude = models.FloatField()
    longitude = models.FloatField()
    is_default = models.BooleanField(default=False)
    high_risk = models.BooleanField(default=False)

    def __str__(self):
        return f"{self.name} ({self.location_id})"


# ---------------------------------------------------------------------------
# Weather Models
# ---------------------------------------------------------------------------
class WeatherReport(models.Model):
    location = models.OneToOneField(MonitoringLocation, on_delete=models.CASCADE, related_name='weather')
    temperature = models.FloatField(default=28.0)
    feels_like = models.FloatField(default=31.0)
    humidity = models.IntegerField(default=75)
    wind_speed = models.FloatField(default=15.0)
    rainfall_rate = models.FloatField(default=0.0)  # mm/h
    rainfall_last_24h = models.FloatField(default=0.0)  # mm
    condition = models.CharField(max_length=150, default='Partly Cloudy')
    condition_icon = models.CharField(max_length=50, default='rain')
    uv_index = models.IntegerField(default=3)
    air_pressure = models.IntegerField(default=1010)
    data_source = models.CharField(max_length=200, default='India Meteorological Department (IMD)')
    last_updated = models.DateTimeField(default=timezone.now)

    def __str__(self):
        return f"Weather for {self.location.name}"


class HeavyRainfallWarning(models.Model):
    weather = models.OneToOneField(WeatherReport, on_delete=models.CASCADE, related_name='heavy_rainfall_warning')
    is_active = models.BooleanField(default=False)
    warning_level = models.CharField(max_length=20, default='YELLOW')  # YELLOW, ORANGE, RED
    title = models.CharField(max_length=255, blank=True)
    description = models.TextField(blank=True)
    valid_until = models.CharField(max_length=100, blank=True)
    issuing_agency = models.CharField(max_length=200, default='IMD New Delhi')

    def __str__(self):
        return f"Warning: {self.title} ({self.warning_level})"


class HourlyForecast(models.Model):
    weather = models.ForeignKey(WeatherReport, on_delete=models.CASCADE, related_name='hourly_forecast')
    time_label = models.CharField(max_length=50)  # e.g. "12 PM", "01 PM"
    temperature = models.FloatField()
    rain_probability = models.IntegerField(default=0)  # 0 - 100%
    rainfall_mm = models.FloatField(default=0.0)
    condition = models.CharField(max_length=100)
    icon = models.CharField(max_length=50, default='rain')
    order = models.IntegerField(default=0)

    class Meta:
        ordering = ['order', 'id']


class DailyForecast(models.Model):
    weather = models.ForeignKey(WeatherReport, on_delete=models.CASCADE, related_name='seven_day_forecast')
    day = models.CharField(max_length=50)  # e.g. "Today", "Tomorrow", "Wednesday"
    date = models.CharField(max_length=50)  # e.g. "16 Nov"
    max_temp = models.FloatField()
    min_temp = models.FloatField()
    rain_probability = models.IntegerField(default=0)
    total_rainfall_mm = models.FloatField(default=0.0)
    condition = models.CharField(max_length=100)
    summary = models.CharField(max_length=255)
    order = models.IntegerField(default=0)

    class Meta:
        ordering = ['order', 'id']


# ---------------------------------------------------------------------------
# Flood Risk Models
# ---------------------------------------------------------------------------
class FloodRiskReport(models.Model):
    RISK_CHOICES = [
        ('LOW', 'Low'),
        ('MODERATE', 'Moderate'),
        ('HIGH', 'High'),
        ('SEVERE', 'Severe'),
    ]

    location = models.OneToOneField(MonitoringLocation, on_delete=models.CASCADE, related_name='flood_risk')
    risk_level = models.CharField(max_length=20, choices=RISK_CHOICES, default='LOW')
    risk_score = models.IntegerField(default=20)  # 0 - 100
    rainfall_24h_mm = models.FloatField(default=0.0)
    rainfall_48h_predicted_mm = models.FloatField(default=0.0)
    soil_saturation_percent = models.FloatField(default=50.0)
    risk_explanation = models.TextField()
    is_demonstration_data = models.BooleanField(default=False)
    data_source = models.CharField(max_length=255, default='Central Water Commission (CWC) & ML Hydrology Model')
    last_updated = models.DateTimeField(default=timezone.now)

    # Uncertainty subfield metrics
    confidence_score = models.FloatField(default=0.88)
    lower_bound_score = models.FloatField(default=65.0)
    upper_bound_score = models.FloatField(default=85.0)
    model_name = models.CharField(max_length=200, default='Hydrological Ensemble ML v2.4 (Gradient Boosting + LSTM)')
    uncertainty_description = models.TextField(
        default='Prediction interval at 90% confidence level based on 48h rainfall ensemble forecasts and upstream discharge.'
    )

    def __str__(self):
        return f"Flood Risk: {self.location.name} [{self.risk_level}]"


class RiverGaugeStation(models.Model):
    TREND_CHOICES = [
        ('RISING', 'Rising'),
        ('FALLING', 'Falling'),
        ('STEADY', 'Steady'),
    ]

    flood_risk = models.OneToOneField(FloodRiskReport, on_delete=models.CASCADE, related_name='river_gauge')
    river_name = models.CharField(max_length=150)
    station_name = models.CharField(max_length=150)
    current_level_meters = models.FloatField()
    warning_level_meters = models.FloatField()
    danger_level_meters = models.FloatField()
    highest_flood_level_meters = models.FloatField()
    trend = models.CharField(max_length=20, choices=TREND_CHOICES, default='STEADY')

    def __str__(self):
        return f"{self.river_name} at {self.station_name}"


# ---------------------------------------------------------------------------
# Emergency Alert Model
# ---------------------------------------------------------------------------
class EmergencyAlert(models.Model):
    SEVERITY_CHOICES = [
        ('LOW', 'Low'),
        ('MODERATE', 'Moderate'),
        ('HIGH', 'High'),
        ('SEVERE', 'Severe'),
    ]

    alert_id = models.CharField(max_length=100, unique=True, primary_key=True)
    title = models.CharField(max_length=255)
    description = models.TextField()
    severity = models.CharField(max_length=20, choices=SEVERITY_CHOICES, default='HIGH')
    affected_location = models.CharField(max_length=200)
    affected_district = models.CharField(max_length=200)
    state = models.CharField(max_length=100)
    issued_at = models.DateTimeField(default=timezone.now)
    valid_until = models.DateTimeField(null=True, blank=True)
    source = models.CharField(max_length=200, default='National Disaster Management Authority (NDMA)')
    is_official_government_warning = models.BooleanField(default=True)
    is_urgent_evacuation = models.BooleanField(default=False)
    recommended_safety_actions = models.JSONField(default=list, help_text="List of strings")
    related_location = models.ForeignKey(
        MonitoringLocation, on_delete=models.SET_NULL, null=True, blank=True, related_name='alerts'
    )

    def __str__(self):
        return f"[{self.severity}] {self.title}"


class AlertUpdateHistory(models.Model):
    alert = models.ForeignKey(EmergencyAlert, on_delete=models.CASCADE, related_name='update_history')
    timestamp = models.DateTimeField(default=timezone.now)
    note = models.TextField()
    revised_severity = models.CharField(max_length=50, null=True, blank=True)

    class Meta:
        ordering = ['-timestamp']


# ---------------------------------------------------------------------------
# Multi-Disaster Monitor Model
# ---------------------------------------------------------------------------
class DisasterMonitor(models.Model):
    TYPE_CHOICES = [
        ('flood', 'Floods & Inundation'),
        ('earthquake', 'Earthquakes (Seismic)'),
        ('landslide', 'Landslides & Debris Flow'),
        ('cyclone', 'Tropical Cyclones'),
        ('heatwave', 'Heatwaves & Thermal Stress'),
        ('drought', 'Drought & Water Scarcity'),
        ('thunderstormLightning', 'Thunderstorms & Lightning'),
        ('tsunami', 'Tsunami & Coastal Surges'),
        ('forestFire', 'Forest Fires & Wildfires'),
    ]

    type = models.CharField(max_length=50, choices=TYPE_CHOICES, unique=True)
    severity = models.CharField(max_length=20, default='LOW')  # LOW, MODERATE, HIGH, SEVERE
    has_active_verified_warning = models.BooleanField(default=False)
    status_summary = models.TextField()
    affected_regions = models.CharField(max_length=255)
    safety_advisory = models.TextField()
    reporting_agency = models.CharField(max_length=150, default='NDMA / IMD / CWC')
    last_checked = models.DateTimeField(default=timezone.now)

    def __str__(self):
        return f"{self.get_type_display()} - {self.severity}"


# ---------------------------------------------------------------------------
# Relief Shelter Model
# ---------------------------------------------------------------------------
class Shelter(models.Model):
    shelter_id = models.CharField(max_length=100, unique=True, primary_key=True)
    name = models.CharField(max_length=255)
    address = models.TextField()
    district = models.CharField(max_length=150)
    state = models.CharField(max_length=100)
    latitude = models.FloatField()
    longitude = models.FloatField()
    distance_km = models.FloatField(default=1.5)
    capacity_people = models.IntegerField(default=500)
    current_occupancy = models.IntegerField(default=120)
    is_verified_by_authority = models.BooleanField(default=True)
    managing_authority = models.CharField(max_length=200, default='District Disaster Management Authority (DDMA)')
    contact_phone = models.CharField(max_length=50)
    available_facilities = models.JSONField(default=list, help_text="e.g. ['Drinking Water', 'Medical Aid', 'Food']")
    is_accessible = models.BooleanField(default=True)
    location = models.ForeignKey(
        MonitoringLocation, on_delete=models.SET_NULL, null=True, blank=True, related_name='shelters'
    )

    def __str__(self):
        return f"{self.name} ({self.district})"


# ---------------------------------------------------------------------------
# Emergency Contacts Directory
# ---------------------------------------------------------------------------
class EmergencyContact(models.Model):
    CATEGORY_CHOICES = [
        ('nationalDisaster', 'National Disaster Helplines'),
        ('stateDistrict', 'State & District Helplines'),
        ('medicalRescue', 'Medical & Ambulance'),
        ('policeFire', 'Police & Fire Emergency'),
        ('personalFamily', 'Family & Personal Contacts'),
    ]

    contact_id = models.CharField(max_length=100, unique=True, primary_key=True)
    title = models.CharField(max_length=200)
    subtitle = models.CharField(max_length=255)
    phone_number = models.CharField(max_length=50)
    category = models.CharField(max_length=50, choices=CATEGORY_CHOICES, default='nationalDisaster')
    is_official = models.BooleanField(default=True)
    is_toll_free = models.BooleanField(default=False)
    notes = models.TextField(blank=True, null=True)

    def __str__(self):
        return f"{self.title}: {self.phone_number}"


class SavedLocation(models.Model):
    name = models.CharField(max_length=200)
    district = models.CharField(max_length=150, blank=True, default='')
    state = models.CharField(max_length=150, blank=True, default='')
    latitude = models.FloatField()
    longitude = models.FloatField()
    is_favorite = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-is_favorite', 'name']

    def __str__(self):
        return f"{self.name} ({self.state})"
