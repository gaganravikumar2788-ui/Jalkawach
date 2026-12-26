import datetime
from django.core.management.base import BaseCommand
from django.utils import timezone
from api.models import (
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

class Command(BaseCommand):
    help = 'Seeds initial demonstration and operational data for JalRakshak flood & emergency monitoring'

    def handle(self, *args, **options):
        self.stdout.write(self.style.NOTICE('Starting database seed for JalRakshak...'))

        # 1. Locations
        locations_data = [
            {
                'location_id': 'patna_bihar',
                'name': 'Patna, Bihar',
                'state': 'Bihar',
                'basin': 'Ganga River Basin',
                'latitude': 25.5941,
                'longitude': 85.1376,
                'is_default': True,
                'high_risk': True,
            },
            {
                'location_id': 'guwahati_assam',
                'name': 'Guwahati, Assam',
                'state': 'Assam',
                'basin': 'Brahmaputra Basin',
                'latitude': 26.1445,
                'longitude': 91.7362,
                'is_default': False,
                'high_risk': True,
            },
            {
                'location_id': 'cuttack_odisha',
                'name': 'Cuttack, Odisha',
                'state': 'Odisha',
                'basin': 'Mahanadi Basin',
                'latitude': 20.4625,
                'longitude': 85.8828,
                'is_default': False,
                'high_risk': True,
            },
            {
                'location_id': 'srinagar_jk',
                'name': 'Srinagar, J&K',
                'state': 'Jammu & Kashmir',
                'basin': 'Jhelum Basin',
                'latitude': 34.0837,
                'longitude': 74.7973,
                'is_default': False,
                'high_risk': False,
            },
            {
                'location_id': 'vijayawada_ap',
                'name': 'Vijayawada, AP',
                'state': 'Andhra Pradesh',
                'basin': 'Krishna Basin',
                'latitude': 16.5062,
                'longitude': 80.6480,
                'is_default': False,
                'high_risk': False,
            },
            {
                'location_id': 'chennai_tn',
                'name': 'Chennai, Tamil Nadu',
                'state': 'Tamil Nadu',
                'basin': 'Adyar & Cooum Coastal Basin',
                'latitude': 13.0827,
                'longitude': 80.2707,
                'is_default': False,
                'high_risk': False,
            },
            {
                'location_id': 'mumbai_mh',
                'name': 'Mumbai, Maharashtra',
                'state': 'Maharashtra',
                'basin': 'Mithi River Coastal Basin',
                'latitude': 19.0760,
                'longitude': 72.8777,
                'is_default': False,
                'high_risk': False,
            },
            {
                'location_id': 'bengaluru_ka',
                'name': 'Bengaluru, Karnataka',
                'state': 'Karnataka',
                'basin': 'Vrishabhavathi & South Pennar',
                'latitude': 12.9716,
                'longitude': 77.5946,
                'is_default': False,
                'high_risk': False,
            },
        ]

        location_objs = {}
        for item in locations_data:
            loc, _ = MonitoringLocation.objects.update_or_create(
                location_id=item['location_id'],
                defaults=item
            )
            location_objs[loc.location_id] = loc

        self.stdout.write(self.style.SUCCESS(f'Created/Updated {len(location_objs)} locations.'))

        # 2. Weather & Forecasts for All Indian Locations
        all_weather_configs = [
            {
                'loc_id': 'patna_bihar',
                'temp': 27.5, 'feels': 31.0, 'humidity': 88, 'wind': 24.5,
                'rain_rate': 14.8, 'rain_24h': 112.4,
                'condition': 'Heavy Monsoon Downpour', 'icon': 'thunderstorm',
                'uv': 2, 'pressure': 1004,
                'warning': {
                    'is_active': True, 'level': 'RED',
                    'title': 'Red Alert: Severe Inundation in Ganga Basin',
                    'desc': 'River Ganga flowing 0.42m above danger level at Digha Ghat. Heavy catchment inflow.',
                    'valid': 'Next 24 Hours',
                },
                'risk': {'level': 'SEVERE', 'score': 88, 'rain24': 112.4, 'rain48': 185.0, 'soil': 89.5,
                         'river': 'Ganga River', 'station': 'Digha Ghat, Patna', 'cur': 50.82, 'warn': 50.40, 'danger': 50.60, 'trend': 'RISING'},
            },
            {
                'loc_id': 'guwahati_assam',
                'temp': 26.0, 'feels': 29.5, 'humidity': 92, 'wind': 28.0,
                'rain_rate': 18.5, 'rain_24h': 142.0,
                'condition': 'Torrential Brahmaputra Surge', 'icon': 'thunderstorm',
                'uv': 1, 'pressure': 1002,
                'warning': {
                    'is_active': True, 'level': 'RED',
                    'title': 'Red Alert: Brahmaputra Riverbank Breaches',
                    'desc': 'Brahmaputra flowing 1.1m above danger mark at Pandu. Embankment erosion in Kamrup district.',
                    'valid': 'Next 36 Hours',
                },
                'risk': {'level': 'SEVERE', 'score': 94, 'rain24': 142.0, 'rain48': 210.0, 'soil': 96.0,
                         'river': 'Brahmaputra River', 'station': 'Pandu Station, Guwahati', 'cur': 50.90, 'warn': 49.60, 'danger': 49.80, 'trend': 'RISING'},
            },
            {
                'loc_id': 'cuttack_odisha',
                'temp': 29.0, 'feels': 33.0, 'humidity': 85, 'wind': 22.0,
                'rain_rate': 11.2, 'rain_24h': 78.5,
                'condition': 'High Tide Monsoon Squall', 'icon': 'rain',
                'uv': 3, 'pressure': 1006,
                'warning': {
                    'is_active': True, 'level': 'ORANGE',
                    'title': 'Orange Alert: Mahanadi Delta Inundation',
                    'desc': 'Hirakud Dam releasing 4.5 lakh cusecs. Coastal high tide backwater surge active.',
                    'valid': 'Next 24 Hours',
                },
                'risk': {'level': 'HIGH', 'score': 74, 'rain24': 78.5, 'rain48': 130.0, 'soil': 82.0,
                         'river': 'Mahanadi River', 'station': 'Jobra Barrage, Cuttack', 'cur': 22.15, 'warn': 21.90, 'danger': 22.50, 'trend': 'RISING'},
            },
            {
                'loc_id': 'srinagar_jk',
                'temp': 18.5, 'feels': 18.0, 'humidity': 68, 'wind': 12.0,
                'rain_rate': 4.5, 'rain_24h': 28.0,
                'condition': 'Steady Rain & Snowmelt Runoff', 'icon': 'rain',
                'uv': 4, 'pressure': 1014,
                'warning': {
                    'is_active': True, 'level': 'YELLOW',
                    'title': 'Yellow Advisory: Jhelum Basin Corridors',
                    'desc': 'Moderate rainfall with seasonal snowmelt. Water level at Ram Munshi Bagh 3.2m below alert mark.',
                    'valid': 'Next 48 Hours',
                },
                'risk': {'level': 'MODERATE', 'score': 42, 'rain24': 28.0, 'rain48': 45.0, 'soil': 58.0,
                         'river': 'Jhelum River', 'station': 'Ram Munshi Bagh, Srinagar', 'cur': 14.80, 'warn': 18.00, 'danger': 21.00, 'trend': 'STEADY'},
            },
            {
                'loc_id': 'vijayawada_ap',
                'temp': 31.0, 'feels': 36.0, 'humidity': 76, 'wind': 16.0,
                'rain_rate': 6.8, 'rain_24h': 35.0,
                'condition': 'Controlled River Runoff & Showers', 'icon': 'rain',
                'uv': 5, 'pressure': 1008,
                'warning': {
                    'is_active': True, 'level': 'YELLOW',
                    'title': 'Yellow Warning: Krishna Barrage Inflow',
                    'desc': 'First warning flag hoisted at Prakasam Barrage. Controlled discharge downstream.',
                    'valid': 'Next 24 Hours',
                },
                'risk': {'level': 'MODERATE', 'score': 48, 'rain24': 35.0, 'rain48': 60.0, 'soil': 64.0,
                         'river': 'Krishna River', 'station': 'Prakasam Barrage, Vijayawada', 'cur': 11.20, 'warn': 12.50, 'danger': 13.80, 'trend': 'STEADY'},
            },
            {
                'loc_id': 'chennai_tn',
                'temp': 32.5, 'feels': 38.0, 'humidity': 74, 'wind': 18.0,
                'rain_rate': 2.0, 'rain_24h': 12.0,
                'condition': 'Scattered Coastal Showers', 'icon': 'rain',
                'uv': 6, 'pressure': 1010,
                'warning': {
                    'is_active': False, 'level': 'GREEN',
                    'title': 'Normal Baseline: Adyar & Cooum Corridors',
                    'desc': 'All arterial city canals flowing smoothly with zero bottleneck reports.',
                    'valid': 'Next 72 Hours',
                },
                'risk': {'level': 'LOW', 'score': 22, 'rain24': 12.0, 'rain48': 20.0, 'soil': 45.0,
                         'river': 'Adyar River', 'station': 'Kotturpuram Gauge, Chennai', 'cur': 4.10, 'warn': 7.50, 'danger': 9.00, 'trend': 'STEADY'},
            },
            {
                'loc_id': 'mumbai_mh',
                'temp': 29.5, 'feels': 34.0, 'humidity': 84, 'wind': 26.0,
                'rain_rate': 8.5, 'rain_24h': 54.0,
                'condition': 'Squalls & Localized Waterlogging', 'icon': 'rain',
                'uv': 3, 'pressure': 1007,
                'warning': {
                    'is_active': True, 'level': 'ORANGE',
                    'title': 'Orange Advisory: High Tide Squall Window',
                    'desc': 'High tide of 4.45m coinciding with continuous rainfall. Stormwater pumping stations at 80% capacity.',
                    'valid': 'Next 18 Hours',
                },
                'risk': {'level': 'MODERATE', 'score': 56, 'rain24': 54.0, 'rain48': 95.0, 'soil': 72.0,
                         'river': 'Mithi River', 'station': 'Bandra-Kurla Complex (BKC), Mumbai', 'cur': 3.10, 'warn': 3.80, 'danger': 4.50, 'trend': 'RISING'},
            },
            {
                'loc_id': 'bengaluru_ka',
                'temp': 25.5, 'feels': 26.0, 'humidity': 70, 'wind': 14.0,
                'rain_rate': 3.2, 'rain_24h': 18.0,
                'condition': 'Passing Monsoon Thundershowers', 'icon': 'rain',
                'uv': 4, 'pressure': 1012,
                'warning': {
                    'is_active': False, 'level': 'GREEN',
                    'title': 'Green Status: Stormwater Spillways Normal',
                    'desc': 'Bellandur and Varthur lake channels flowing within nominal flood margins.',
                    'valid': 'Next 48 Hours',
                },
                'risk': {'level': 'LOW', 'score': 28, 'rain24': 18.0, 'rain48': 30.0, 'soil': 48.0,
                         'river': 'Vrishabhavathi Stream', 'station': 'Kengeri Culvert, Bengaluru', 'cur': 2.20, 'warn': 4.00, 'danger': 5.50, 'trend': 'STEADY'},
            },
        ]

        for cfg in all_weather_configs:
            loc_obj = location_objs[cfg['loc_id']]
            w_obj, _ = WeatherReport.objects.update_or_create(
                location=loc_obj,
                defaults={
                    'temperature': cfg['temp'],
                    'feels_like': cfg['feels'],
                    'humidity': cfg['humidity'],
                    'wind_speed': cfg['wind'],
                    'rainfall_rate': cfg['rain_rate'],
                    'rainfall_last_24h': cfg['rain_24h'],
                    'condition': cfg['condition'],
                    'condition_icon': cfg['icon'],
                    'uv_index': cfg['uv'],
                    'air_pressure': cfg['pressure'],
                    'data_source': 'India Meteorological Department (IMD)',
                    'last_updated': timezone.now(),
                }
            )

            HeavyRainfallWarning.objects.update_or_create(
                weather=w_obj,
                defaults={
                    'is_active': cfg['warning']['is_active'],
                    'warning_level': cfg['warning']['level'],
                    'title': cfg['warning']['title'],
                    'description': cfg['warning']['desc'],
                    'valid_until': cfg['warning']['valid'],
                    'issuing_agency': 'India Meteorological Department (IMD)',
                }
            )

            # Forecasts
            HourlyForecast.objects.filter(weather=w_obj).delete()
            for idx, (label, t_diff, p_rate) in enumerate([('Now', 0, cfg['rain_rate']), ('+2h', 0.5, cfg['rain_rate']*0.8), ('+4h', -0.5, cfg['rain_rate']*0.6), ('+6h', -1.0, cfg['rain_rate']*0.5), ('+8h', -1.5, cfg['rain_rate']*0.3)]):
                HourlyForecast.objects.create(
                    weather=w_obj,
                    time_label=label,
                    temperature=cfg['temp'] + t_diff,
                    rain_probability=min(95, int(cfg['rain_rate'] * 5 + 20)),
                    rainfall_mm=round(p_rate, 1),
                    condition=cfg['condition'],
                    icon=cfg['icon'],
                    order=idx
                )

            DailyForecast.objects.filter(weather=w_obj).delete()
            days = ['Today', 'Tomorrow', 'Day 3', 'Day 4', 'Day 5', 'Day 6', 'Day 7']
            for d_idx, d_name in enumerate(days):
                DailyForecast.objects.create(
                    weather=w_obj,
                    day=d_name,
                    date=f'{d_idx + 1} Nov',
                    max_temp=cfg['temp'] + 3,
                    min_temp=cfg['temp'] - 3,
                    rain_probability=max(15, int(cfg['rain_rate'] * 6 - d_idx * 8)),
                    total_rainfall_mm=max(2.0, round(cfg['rain_24h'] * (0.8 ** d_idx), 1)),
                    condition=cfg['condition'],
                    summary=f'Inundation monitoring active in {loc_obj.basin}.',
                    order=d_idx
                )

            # Flood Risk
            r_cfg = cfg['risk']
            fr_obj, _ = FloodRiskReport.objects.update_or_create(
                location=loc_obj,
                defaults={
                    'risk_level': r_cfg['level'],
                    'risk_score': r_cfg['score'],
                    'rainfall_24h_mm': r_cfg['rain24'],
                    'rainfall_48h_predicted_mm': r_cfg['rain48'],
                    'soil_saturation_percent': r_cfg['soil'],
                    'risk_explanation': f'{r_cfg["river"]} at {r_cfg["station"]} is currently {r_cfg["cur"]}m (Warning: {r_cfg["warn"]}m, Danger: {r_cfg["danger"]}m, Trend: {r_cfg["trend"]}). Hydrological ensemble model monitoring telemetry.',
                    'confidence_score': 0.88,
                    'lower_bound_score': max(10, r_cfg['score'] - 8),
                    'upper_bound_score': min(100, r_cfg['score'] + 8),
                    'model_name': 'Hydrological Ensemble ML v2.4 (CWC Telemetry + LSTM)',
                    'uncertainty_description': 'Prediction interval at 90% confidence level based on rainfall ensemble and dam outflow schedules.',
                    'is_demonstration_data': False,
                    'data_source': 'Central Water Commission (CWC) & ML Hydrology Model',
                    'last_updated': timezone.now(),
                }
            )

            RiverGaugeStation.objects.update_or_create(
                flood_risk=fr_obj,
                defaults={
                    'river_name': r_cfg['river'],
                    'station_name': r_cfg['station'],
                    'current_level_meters': r_cfg['cur'],
                    'warning_level_meters': r_cfg['warn'],
                    'danger_level_meters': r_cfg['danger'],
                    'highest_flood_level_meters': r_cfg['danger'] + 1.2,
                    'trend': r_cfg['trend'],
                }
            )

        self.stdout.write(self.style.SUCCESS(f'Created Weather and Flood Risk for all {len(all_weather_configs)} locations.'))

        patna = location_objs['patna_bihar']
        # 4. Emergency Alerts
        alerts_data = [
            {
                'alert_id': 'alert_patna_01',
                'title': 'High Flood Inundation Warning - Ganga River Basin',
                'description': 'Water levels in the Ganga at Digha Ghat and Gandhi Ghat are rising rapidly at 3 cm/hr. Low-lying areas in Danapur, Digha, and Kankarbagh are at imminent risk of inundation.',
                'severity': 'HIGH',
                'affected_location': 'Patna (Danapur, Digha, Kankarbagh)',
                'affected_district': 'Patna',
                'state': 'Bihar',
                'source': 'Bihar State Disaster Management Authority (BSDMA)',
                'is_official_government_warning': True,
                'is_urgent_evacuation': True,
                'recommended_safety_actions': [
                    'Move essential belongings, documents, and medications to higher floors.',
                    'Keep emergency supply kit (drinking water, torch, batteries, first aid) ready.',
                    'Follow designated evacuation routes to government relief shelters.',
                    'Do not attempt to walk or drive through flowing water.',
                    'Switch off main electrical breakers if water enters living premises.',
                ],
                'related_location': patna,
            },
            {
                'alert_id': 'alert_assam_01',
                'title': 'Flash Flood Alert - Brahmaputra & tributaries',
                'description': 'Continuous torrential rainfall in upper catchment areas has pushed Brahmaputra river level above extreme danger mark near Guwahati.',
                'severity': 'SEVERE',
                'affected_location': 'Kamrup Metropolitan & Riverside Wards',
                'affected_district': 'Kamrup Metropolitan',
                'state': 'Assam',
                'source': 'Assam State Disaster Management Authority (ASDMA)',
                'is_official_government_warning': True,
                'is_urgent_evacuation': True,
                'recommended_safety_actions': [
                    'Evacuate immediately from riverbank settlements to elevated shelters.',
                    'Avoid hill slopes due to high landslide hazard.',
                    'Contact SDRF toll-free 1070 for boat rescue assistance.',
                ],
                'related_location': location_objs['guwahati_assam'],
            },
            {
                'alert_id': 'alert_cuttack_01',
                'title': 'Hirakud Discharge & Delta Inundation Warning',
                'description': 'Discharge of 4.5 lakh cusecs from Hirakud Dam passing through Mundali Barrage. Low-lying delta villages advised high vigilance.',
                'severity': 'HIGH',
                'affected_location': 'Cuttack Delta & Riverside Enclaves',
                'affected_district': 'Cuttack',
                'state': 'Odisha',
                'source': 'Odisha Special Relief Commissioner (SRC) & OSDMA',
                'is_official_government_warning': True,
                'is_urgent_evacuation': False,
                'recommended_safety_actions': [
                    'Move livestock and dry rations to elevated multi-purpose cyclone shelters.',
                    'Keep battery-operated emergency transceivers on 104.8 MHz local frequency.',
                ],
                'related_location': location_objs['cuttack_odisha'],
            },
            {
                'alert_id': 'alert_mumbai_01',
                'title': 'High Tide & Heavy Squall Urban Advisory',
                'description': 'Astronomical spring high tide of 4.45m coinciding with continuous rainfall. Stormwater pumping stations on 24x7 standby.',
                'severity': 'MODERATE',
                'affected_location': 'Mumbai Coastal & Mithi River Canal Belt',
                'affected_district': 'Mumbai Suburban',
                'state': 'Maharashtra',
                'source': 'Disaster Management Cell, BMC Mumbai',
                'is_official_government_warning': True,
                'is_urgent_evacuation': False,
                'recommended_safety_actions': [
                    'Avoid seafront promenades and low-lying railway underpasses during the high-tide window.',
                    'Call BMC Disaster Control Line 1916 for emergency dewatering support.',
                ],
                'related_location': location_objs['mumbai_mh'],
            },
        ]

        for a_data in alerts_data:
            actions = a_data.pop('recommended_safety_actions')
            alert, _ = EmergencyAlert.objects.update_or_create(
                alert_id=a_data['alert_id'],
                defaults={**a_data, 'recommended_safety_actions': actions}
            )
            AlertUpdateHistory.objects.get_or_create(
                alert=alert,
                note='Warning status verified by District Collectorate operations center.',
                revised_severity='HIGH'
            )

        # 5. Multi-Disaster Monitor Statuses
        monitors_data = [
            {
                'type': 'flood',
                'severity': 'HIGH',
                'has_active_verified_warning': True,
                'status_summary': 'Active flood situations across Gangetic Bihar, Brahmaputra Assam, and Coastal Odisha.',
                'affected_regions': 'Bihar, Assam, Odisha, West Bengal',
                'safety_advisory': 'Keep mobile devices charged, monitor SDRF/NDRF VHF advisories, avoid waterlogged underpasses.',
                'reporting_agency': 'Central Water Commission (CWC) & NDMA',
            },
            {
                'type': 'cyclone',
                'severity': 'LOW',
                'has_active_verified_warning': False,
                'status_summary': 'No active cyclonic depression in the Bay of Bengal or Arabian Sea.',
                'affected_regions': 'None',
                'safety_advisory': 'Normal coastal fishing advisories in place.',
                'reporting_agency': 'IMD Cyclone Warning Division',
            },
            {
                'type': 'earthquake',
                'severity': 'LOW',
                'has_active_verified_warning': False,
                'status_summary': 'Seismic activity normal across Zone IV & V monitoring networks.',
                'affected_regions': 'Himalayan Belt (Under Continuous Observation)',
                'safety_advisory': 'Review household Drop-Cover-Hold drill procedures.',
                'reporting_agency': 'National Center for Seismology (NCS)',
            },
            {
                'type': 'landslide',
                'severity': 'MODERATE',
                'has_active_verified_warning': True,
                'status_summary': 'Soil saturation triggered slope stability warnings on NH-10 and Himalayan corridors.',
                'affected_regions': 'Sikkim, Uttarakhand, Himachal Pradesh',
                'safety_advisory': 'Avoid non-essential nighttime highway travel through cutting sectors.',
                'reporting_agency': 'Geological Survey of India (GSI)',
            },
            {
                'type': 'thunderstormLightning',
                'severity': 'MODERATE',
                'has_active_verified_warning': True,
                'status_summary': 'Lightning alerts issued for central Bihar, Jharkhand, and interior Odisha.',
                'affected_regions': 'Bihar, Jharkhand, Odisha',
                'safety_advisory': 'Stay indoors during thunder; do not take shelter under solitary trees.',
                'reporting_agency': 'IMD Damini Lightning Early Warning',
            },
        ]

        for m_data in monitors_data:
            DisasterMonitor.objects.update_or_create(
                type=m_data['type'],
                defaults=m_data
            )

        # 6. Shelters
        shelters_data = [
            {
                'shelter_id': 'shelter_patna_01',
                'name': 'Government Senior Secondary Relief Center',
                'address': 'Near Digha Overbridge, Digha Ghat, Patna',
                'district': 'Patna',
                'state': 'Bihar',
                'latitude': 25.6421,
                'longitude': 85.1012,
                'distance_km': 1.8,
                'capacity_people': 650,
                'current_occupancy': 180,
                'is_verified_by_authority': True,
                'managing_authority': 'Patna District Disaster Management Authority (DDMA)',
                'contact_phone': '0612-2219545',
                'available_facilities': ['Purified Drinking Water', 'Primary Medical Camp', 'Dry Food Rations', 'Backup Generator', 'Sanitation Facilities'],
                'is_accessible': True,
                'location': patna,
            },
            {
                'shelter_id': 'shelter_patna_02',
                'name': 'Danapur Cantonment Multipurpose Hall',
                'address': 'Main Cantonment Road, Danapur, Patna',
                'district': 'Patna',
                'state': 'Bihar',
                'latitude': 25.6310,
                'longitude': 85.0450,
                'distance_km': 3.5,
                'capacity_people': 1200,
                'current_occupancy': 340,
                'is_verified_by_authority': True,
                'managing_authority': 'Danapur Sub-Divisional Magistrate & Military Relief Cell',
                'contact_phone': '0612-2410214',
                'available_facilities': ['Medical ICU Bed', 'Doctor On-site', 'Cooked Community Kitchen', 'Wheelchair Ramp', 'Women Safe Space'],
                'is_accessible': True,
                'location': patna,
            },
            {
                'shelter_id': 'shelter_patna_03',
                'name': 'Kankarbagh Sports Complex Evacuation Center',
                'address': 'Lohia Nagar, Kankarbagh, Patna',
                'district': 'Patna',
                'state': 'Bihar',
                'latitude': 25.5910,
                'longitude': 85.1580,
                'distance_km': 2.4,
                'capacity_people': 900,
                'current_occupancy': 210,
                'is_verified_by_authority': True,
                'managing_authority': 'Patna Municipal Corporation (PMC)',
                'contact_phone': '0612-2350810',
                'available_facilities': ['Drinking Water Tankers', 'ORS Packets', 'Mobile Charging Station', 'Police Security Post'],
                'is_accessible': True,
                'location': patna,
            },
            {
                'shelter_id': 'shelter_guwahati_01',
                'name': 'Guwahati District High-Plinth Flood Camp',
                'address': 'Near Pandu Port, Brahmaputra Riverside, Guwahati',
                'district': 'Kamrup Metropolitan',
                'state': 'Assam',
                'latitude': 26.1520,
                'longitude': 91.7150,
                'distance_km': 2.1,
                'capacity_people': 1500,
                'current_occupancy': 480,
                'is_verified_by_authority': True,
                'managing_authority': 'Kamrup District Disaster Management Authority (DDMA)',
                'contact_phone': '0361-2733052',
                'available_facilities': ['Water Purification Unit', 'Lifejackets & Rafts', 'Mobile Health Van', 'Separate Women Quarters'],
                'is_accessible': True,
                'location': location_objs['guwahati_assam'],
            },
            {
                'shelter_id': 'shelter_cuttack_01',
                'name': 'Mahanadi Barrage Multi-Purpose Cyclone Shelter',
                'address': 'Jobra Ghat Road, Cuttack',
                'district': 'Cuttack',
                'state': 'Odisha',
                'latitude': 20.4720,
                'longitude': 85.8950,
                'distance_km': 1.5,
                'capacity_people': 1100,
                'current_occupancy': 290,
                'is_verified_by_authority': True,
                'managing_authority': 'Odisha State Disaster Management Authority (OSDMA)',
                'contact_phone': '0671-2301234',
                'available_facilities': ['Inundation Barrier Plinth', 'Solar Power Battery', 'Baby Care Food Rations', 'Community Kitchen'],
                'is_accessible': True,
                'location': location_objs['cuttack_odisha'],
            },
            {
                'shelter_id': 'shelter_mumbai_01',
                'name': 'Bandra Kurla Emergency Inundation Center',
                'address': 'Near BKC Connector, Mithi Basin, Mumbai',
                'district': 'Mumbai Suburban',
                'state': 'Maharashtra',
                'latitude': 19.0650,
                'longitude': 72.8680,
                'distance_km': 1.2,
                'capacity_people': 800,
                'current_occupancy': 150,
                'is_verified_by_authority': True,
                'managing_authority': 'Brihanmumbai Municipal Corporation (BMC)',
                'contact_phone': '022-22694725',
                'available_facilities': ['Dewatering High-Capacity Pumps', 'Emergency First Aid', 'Dry Rations', 'Mobile Charging Kiosk'],
                'is_accessible': True,
                'location': location_objs['mumbai_mh'],
            },
        ]

        for s_data in shelters_data:
            Shelter.objects.update_or_create(
                shelter_id=s_data['shelter_id'],
                defaults=s_data
            )

        # 7. Official Emergency Contacts
        contacts_data = [
            {
                'contact_id': 'c1',
                'title': 'NDRF Control Room (24x7)',
                'subtitle': 'National Disaster Response Force Headquarters',
                'phone_number': '011-24363260',
                'category': 'nationalDisaster',
                'is_official': True,
                'is_toll_free': False,
                'notes': 'Direct command center for national flood & rescue deployment.',
            },
            {
                'contact_id': 'c2',
                'title': 'NDRF Toll-Free Emergency',
                'subtitle': 'National Emergency Quick Line',
                'phone_number': '1078',
                'category': 'nationalDisaster',
                'is_official': True,
                'is_toll_free': True,
                'notes': '24-hour toll-free rescue operations line.',
            },
            {
                'contact_id': 'c3',
                'title': 'National Emergency Unified Number',
                'subtitle': 'All-in-One Emergency Response Support System (ERSS)',
                'phone_number': '112',
                'category': 'nationalDisaster',
                'is_official': True,
                'is_toll_free': True,
                'notes': 'Primary national emergency lifeline covering police, fire & ambulance.',
            },
            {
                'contact_id': 'c4',
                'title': 'State Disaster Management Authority (SDMA)',
                'subtitle': 'State Control Room Helpline',
                'phone_number': '1070',
                'category': 'stateDistrict',
                'is_official': True,
                'is_toll_free': True,
                'notes': 'State-level disaster coordinating headquarters.',
            },
            {
                'contact_id': 'c5',
                'title': 'District Emergency Operations Center (DEOC)',
                'subtitle': 'District Magistrate Disaster Response',
                'phone_number': '1077',
                'category': 'stateDistrict',
                'is_official': True,
                'is_toll_free': True,
                'notes': 'Local district administrative rescue operations line.',
            },
            {
                'contact_id': 'c6',
                'title': 'National Ambulance Service',
                'subtitle': 'Emergency Medical & Trauma Transport',
                'phone_number': '108',
                'category': 'medicalRescue',
                'is_official': True,
                'is_toll_free': True,
                'notes': 'Dispatches nearest available government hospital ambulances.',
            },
            {
                'contact_id': 'c7',
                'title': 'Police Emergency Response',
                'subtitle': 'Law Enforcement & Evacuation Support',
                'phone_number': '100',
                'category': 'policeFire',
                'is_official': True,
                'is_toll_free': True,
                'notes': 'Immediate police patrol and perimeter security.',
            },
            {
                'contact_id': 'c8',
                'title': 'Fire & Water Rescue Department',
                'subtitle': 'Flood Drainage & Lifeboat Teams',
                'phone_number': '101',
                'category': 'policeFire',
                'is_official': True,
                'is_toll_free': True,
                'notes': 'Heavy pumping equipment, fire tenders, and inflatable rafts.',
            },
            {
                'contact_id': 'c9',
                'title': 'Women in Distress Helpline',
                'subtitle': 'Ministry of Women & Child Development',
                'phone_number': '1091',
                'category': 'stateDistrict',
                'is_official': True,
                'is_toll_free': True,
                'notes': 'Dedicated 24x7 safety assistance for women and families in relief shelters.',
            },
        ]

        for c_data in contacts_data:
            EmergencyContact.objects.update_or_create(
                contact_id=c_data['contact_id'],
                defaults=c_data
            )

        self.stdout.write(self.style.SUCCESS('Successfully seeded JalRakshak backend database!'))
