import 'dart:convert';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:latlong2/latlong.dart' as ll;
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../models/ml_flood_prediction_model.dart';
import '../../models/shelter_model.dart';
import '../../providers/app_state_provider.dart';
import '../../providers/contacts_provider.dart';
import '../../providers/ml_prediction_provider.dart';
import '../../providers/shelters_provider.dart';

/// Flood risk classification rendered on the India hazard map:
/// - [high]   -> Red zone   (High risk of coming flood)
/// - [medium] -> Yellow zone (Medium / moderate flood risk)
/// - [low]    -> Green zone  (Low / no flood risk)
enum FloodZoneRisk { high, medium, low }

typedef LatLng = ll.LatLng;

class _HexCell {
  const _HexCell(this.center, this.points, this.risk);

  final LatLng center;
  final List<LatLng> points;
  final FloodZoneRisk risk;
}

class _MapCamera {
  final LatLng target;
  final double zoom;

  const _MapCamera({required this.target, required this.zoom});
}

extension FloodZoneRiskStyle on FloodZoneRisk {
  String get label {
    switch (this) {
      case FloodZoneRisk.high:
        return 'HIGH RISK';
      case FloodZoneRisk.medium:
        return 'MEDIUM RISK';
      case FloodZoneRisk.low:
        return 'NO / LOW RISK';
    }
  }

  String get shortLabel {
    switch (this) {
      case FloodZoneRisk.high:
        return 'Red';
      case FloodZoneRisk.medium:
        return 'Yellow';
      case FloodZoneRisk.low:
        return 'Green';
    }
  }

  String get summary {
    switch (this) {
      case FloodZoneRisk.high:
        return 'High risk of coming flood (heavy rainfall or river surge)';
      case FloodZoneRisk.medium:
        return 'Medium flood risk (moderate rain or elevated river flow)';
      case FloodZoneRisk.low:
        return 'No immediate flood risk (normal flow & low rainfall)';
    }
  }

  Color get color {
    switch (this) {
      case FloodZoneRisk.high:
        return const Color(0xFFDC2626); // Red
      case FloodZoneRisk.medium:
        return const Color(0xFFEAB308); // Yellow
      case FloodZoneRisk.low:
        return const Color(0xFF16A34A); // Green
    }
  }

  Color get borderColor {
    switch (this) {
      case FloodZoneRisk.high:
        return const Color(0xFF991B1B);
      case FloodZoneRisk.medium:
        return const Color(0xFFA16207);
      case FloodZoneRisk.low:
        return const Color(0xFF166534);
    }
  }
}

class WorldFloodZone {
  final String id;
  final String name;
  final String country;
  final String basin;
  final LatLng center;
  final FloodZoneRisk risk;
  final double outerRadiusMeters;
  final double coreRadiusMeters;
  final double currentPrecipMmH;
  final double dailyPrecipMm;
  final double windSpeedKmh;
  final double? windDirectionDegrees;
  final double? temperatureC;
  final double? riverDischargeM3s;
  final double? baselineDischargeM3s;
  final bool isLiveData;

  const WorldFloodZone({
    required this.id,
    required this.name,
    required this.country,
    required this.basin,
    required this.center,
    required this.risk,
    this.outerRadiusMeters = 420000,
    this.coreRadiusMeters = 160000,
    this.currentPrecipMmH = 0,
    this.dailyPrecipMm = 0,
    this.windSpeedKmh = 0,
    this.windDirectionDegrees,
    this.temperatureC,
    this.riverDischargeM3s,
    this.baselineDischargeM3s,
    this.isLiveData = false,
  });

  double? get dischargeRatio {
    if (riverDischargeM3s == null ||
        baselineDischargeM3s == null ||
        baselineDischargeM3s! <= 0) {
      return null;
    }
    return riverDischargeM3s! / baselineDischargeM3s!;
  }

  WorldFloodZone copyWith({
    FloodZoneRisk? risk,
    double? currentPrecipMmH,
    double? dailyPrecipMm,
    double? windSpeedKmh,
    double? windDirectionDegrees,
    double? temperatureC,
    double? riverDischargeM3s,
    double? baselineDischargeM3s,
    bool? isLiveData,
  }) {
    return WorldFloodZone(
      id: id,
      name: name,
      country: country,
      basin: basin,
      center: center,
      risk: risk ?? this.risk,
      outerRadiusMeters: outerRadiusMeters,
      coreRadiusMeters: coreRadiusMeters,
      currentPrecipMmH: currentPrecipMmH ?? this.currentPrecipMmH,
      dailyPrecipMm: dailyPrecipMm ?? this.dailyPrecipMm,
      windSpeedKmh: windSpeedKmh ?? this.windSpeedKmh,
      windDirectionDegrees: windDirectionDegrees ?? this.windDirectionDegrees,
      temperatureC: temperatureC ?? this.temperatureC,
      riverDischargeM3s: riverDischargeM3s ?? this.riverDischargeM3s,
      baselineDischargeM3s: baselineDischargeM3s ?? this.baselineDischargeM3s,
      isLiveData: isLiveData ?? this.isLiveData,
    );
  }
}

class WorldHazardMapScreen extends StatefulWidget {
  const WorldHazardMapScreen({super.key});

  @override
  State<WorldHazardMapScreen> createState() => _WorldHazardMapScreenState();
}

class _WorldHazardMapScreenState extends State<WorldHazardMapScreen> {
  static const _MapCamera _indiaCamera = _MapCamera(
    target: LatLng(22.9734, 78.6569),
    zoom: 4.2,
  );

  final fm.MapController _openStreetMapController = fm.MapController();
  final TextEditingController _searchController = TextEditingController();

  bool _showLegend = true;
  bool _showZones = true;
  bool _showMarkers = true;
  bool _showShelters = true;
  bool _showWind = true;
  bool _isLoadingLive = false;
  bool _isSearching = false;
  bool _isCheckingTap = false;
  String? _statusMessage;
  String? _lastUpdatedLabel;
  FloodZoneRisk? _activeFilter; // null = show all (Red, Yellow, Green)

  WorldFloodZone? _tappedZone;
  List<WorldFloodZone> _zones = [];

  // A simplified mainland outline is used only to keep the equal-size hex grid
  // off neighboring countries. Risk itself comes from the nearest live Indian
  // monitoring point, not from the outline.
  static const List<LatLng> _indiaOutline = [
    LatLng(35.5, 76.8), LatLng(35.2, 78.0), LatLng(34.2, 79.0),
    LatLng(33.2, 79.2), LatLng(32.0, 78.8), LatLng(30.8, 79.4),
    LatLng(29.7, 80.4), LatLng(28.6, 80.7), LatLng(27.4, 82.0),
    LatLng(26.8, 84.0), LatLng(26.9, 86.0), LatLng(27.5, 88.1),
    LatLng(26.8, 88.8), LatLng(25.8, 89.8), LatLng(24.8, 89.1),
    LatLng(23.6, 89.0), LatLng(22.6, 89.3), LatLng(21.5, 90.2),
    LatLng(21.5, 91.2), LatLng(22.4, 92.2), LatLng(23.2, 92.5),
    LatLng(24.4, 93.1), LatLng(25.5, 94.5), LatLng(26.7, 95.8),
    LatLng(28.2, 97.4), LatLng(27.2, 96.5), LatLng(26.1, 95.5),
    LatLng(25.0, 94.7), LatLng(24.0, 94.0), LatLng(23.0, 93.4),
    LatLng(22.0, 92.8), LatLng(21.5, 92.0), LatLng(21.5, 90.5),
    LatLng(21.5, 89.0), LatLng(21.2, 87.5), LatLng(20.5, 86.8),
    LatLng(19.5, 85.8), LatLng(18.2, 84.5), LatLng(17.5, 83.4),
    LatLng(16.3, 82.7), LatLng(14.0, 80.8), LatLng(12.0, 80.4),
    LatLng(10.0, 80.2), LatLng(8.0, 77.5), LatLng(8.3, 77.2),
    LatLng(8.5, 76.5), LatLng(10.0, 75.3), LatLng(12.0, 74.5),
    LatLng(14.0, 73.8), LatLng(16.0, 73.2), LatLng(18.0, 72.7),
    LatLng(20.0, 72.0), LatLng(21.5, 70.5), LatLng(23.0, 68.5),
    LatLng(24.3, 68.7), LatLng(25.4, 70.3), LatLng(26.7, 70.2),
    LatLng(28.0, 70.4), LatLng(29.2, 71.2), LatLng(30.4, 72.6),
    LatLng(31.8, 74.0), LatLng(33.2, 74.5), LatLng(34.3, 75.0),
    LatLng(35.5, 76.8),
  ];

  // The mainland ring above cannot represent the Northeast because Bangladesh
  // separates it from the Siliguri corridor. Keep these approximate state
  // outlines as separate India polygons so hexes and listed shelters render.
  static const List<List<LatLng>> _northEastOutlines = [
    [ // Arunachal Pradesh
      LatLng(26.5, 91.5), LatLng(27.0, 91.6), LatLng(28.0, 92.0),
      LatLng(29.5, 93.2), LatLng(29.3, 97.4), LatLng(27.4, 96.5),
      LatLng(26.5, 95.5), LatLng(26.5, 91.5),
    ],
    [ // Assam
      LatLng(24.0, 89.6), LatLng(25.0, 89.5), LatLng(26.2, 89.7),
      LatLng(27.8, 89.8), LatLng(28.2, 93.0), LatLng(27.8, 95.6),
      LatLng(26.8, 96.1), LatLng(25.7, 95.3), LatLng(24.8, 93.7),
      LatLng(24.0, 92.4), LatLng(24.0, 89.6),
    ],
    [ // Meghalaya
      LatLng(25.0, 89.7), LatLng(26.2, 89.8), LatLng(26.2, 92.8),
      LatLng(25.0, 92.6), LatLng(25.0, 89.7),
    ],
    [ // Nagaland
      LatLng(25.1, 93.3), LatLng(26.9, 93.3), LatLng(27.2, 95.3),
      LatLng(25.5, 95.5), LatLng(25.1, 93.3),
    ],
    [ // Manipur
      LatLng(23.8, 93.0), LatLng(25.8, 93.0), LatLng(25.7, 94.8),
      LatLng(24.0, 94.8), LatLng(23.8, 93.0),
    ],
    [ // Mizoram
      LatLng(21.9, 92.1), LatLng(24.6, 92.0), LatLng(24.4, 93.5),
      LatLng(22.0, 93.7), LatLng(21.9, 92.1),
    ],
    [ // Tripura
      LatLng(22.9, 91.0), LatLng(24.5, 91.0), LatLng(24.5, 92.5),
      LatLng(23.0, 92.6), LatLng(22.9, 91.0),
    ],
  ];

  // Bundled fallback points are India-only. The live India district catalog
  // replaces this list when the backend is reachable.
  static const List<WorldFloodZone> _seedZones = [
    // South & Southeast Asia
    WorldFloodZone(
      id: 'in_patna',
      name: 'Patna',
      country: 'India',
      basin: 'Ganga River Basin',
      center: LatLng(25.5941, 85.1376),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 260000,
      coreRadiusMeters: 100000,
    ),
    WorldFloodZone(
      id: 'in_guwahati',
      name: 'Guwahati',
      country: 'India',
      basin: 'Brahmaputra Basin',
      center: LatLng(26.1445, 91.7362),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 250000,
      coreRadiusMeters: 95000,
    ),
    WorldFloodZone(
      id: 'in_cuttack',
      name: 'Cuttack',
      country: 'India',
      basin: 'Mahanadi Delta',
      center: LatLng(20.4625, 85.8828),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 220000,
      coreRadiusMeters: 85000,
    ),
    WorldFloodZone(
      id: 'in_mumbai',
      name: 'Mumbai',
      country: 'India',
      basin: 'Mithi Coastal Basin',
      center: LatLng(19.0760, 72.8777),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 220000,
      coreRadiusMeters: 85000,
    ),
    WorldFloodZone(
      id: 'in_bengaluru',
      name: 'Bengaluru',
      country: 'India',
      basin: 'South Pennar Basin',
      center: LatLng(12.9716, 77.5946),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 200000,
      coreRadiusMeters: 78000,
    ),
    // Offline samples preserve Seven Sisters and Tamil Nadu/east-coast reach.
    WorldFloodZone(id: 'in_pasighat', name: 'Pasighat', country: 'India', basin: 'East Siang, Arunachal Pradesh', center: LatLng(28.0669, 95.3268), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_itanagar', name: 'Itanagar', country: 'India', basin: 'Papum Pare, Arunachal Pradesh', center: LatLng(27.0844, 93.6053), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_dibrugarh', name: 'Dibrugarh', country: 'India', basin: 'Dibrugarh, Assam', center: LatLng(27.4728, 94.9120), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_imphal', name: 'Imphal', country: 'India', basin: 'Imphal West, Manipur', center: LatLng(24.8170, 93.9368), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_thoubal', name: 'Thoubal', country: 'India', basin: 'Thoubal, Manipur', center: LatLng(24.6388, 94.0100), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_tura', name: 'Tura', country: 'India', basin: 'West Garo Hills, Meghalaya', center: LatLng(25.5140, 90.2020), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_shillong', name: 'Shillong', country: 'India', basin: 'East Khasi Hills, Meghalaya', center: LatLng(25.5788, 91.8933), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_aizawl', name: 'Aizawl', country: 'India', basin: 'Aizawl, Mizoram', center: LatLng(23.7271, 92.7176), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_lunglei', name: 'Lunglei', country: 'India', basin: 'Lunglei, Mizoram', center: LatLng(22.8897, 92.7360), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_dimapur', name: 'Dimapur', country: 'India', basin: 'Dimapur, Nagaland', center: LatLng(25.9091, 93.7266), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_kohima', name: 'Kohima', country: 'India', basin: 'Kohima, Nagaland', center: LatLng(25.6751, 94.1086), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_agartala', name: 'Agartala', country: 'India', basin: 'West Tripura', center: LatLng(23.8315, 91.2868), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_sonamura', name: 'Sonamura', country: 'India', basin: 'Sepahijala, Tripura', center: LatLng(23.4758, 91.2659), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_chennai', name: 'Chennai', country: 'India', basin: 'Adyar-Cooum Basin', center: LatLng(13.0827, 80.2707), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_visakhapatnam', name: 'Visakhapatnam', country: 'India', basin: 'Visakhapatnam Coast', center: LatLng(17.6868, 83.2185), risk: FloodZoneRisk.low),
    WorldFloodZone(id: 'in_kanyakumari', name: 'Kanyakumari', country: 'India', basin: 'Southern Tamil Nadu Coast', center: LatLng(8.0883, 77.5385), risk: FloodZoneRisk.low),
    WorldFloodZone(
      id: 'bd_dhaka',
      name: 'Dhaka',
      country: 'Bangladesh',
      basin: 'Ganges-Brahmaputra Delta',
      center: LatLng(23.8103, 90.4125),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 260000,
      coreRadiusMeters: 100000,
    ),
    WorldFloodZone(
      id: 'pk_karachi',
      name: 'Karachi',
      country: 'Pakistan',
      basin: 'Lower Indus Delta',
      center: LatLng(24.8607, 67.0011),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 300000,
      coreRadiusMeters: 115000,
    ),
    WorldFloodZone(
      id: 'th_bangkok',
      name: 'Bangkok',
      country: 'Thailand',
      basin: 'Chao Phraya Basin',
      center: LatLng(13.7563, 100.5018),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 320000,
      coreRadiusMeters: 120000,
    ),
    WorldFloodZone(
      id: 'my_kuala_lumpur',
      name: 'Kuala Lumpur',
      country: 'Malaysia',
      basin: 'Klang River Basin',
      center: LatLng(3.1390, 101.6869),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 280000,
      coreRadiusMeters: 110000,
    ),
    WorldFloodZone(
      id: 'id_jakarta',
      name: 'Jakarta',
      country: 'Indonesia',
      basin: 'Ciliwung Coastal Basin',
      center: LatLng(-6.2088, 106.8456),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 340000,
      coreRadiusMeters: 130000,
    ),
    WorldFloodZone(
      id: 'ph_manila',
      name: 'Manila',
      country: 'Philippines',
      basin: 'Pasig-Marikina Basin',
      center: LatLng(14.5995, 120.9842),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 320000,
      coreRadiusMeters: 120000,
    ),
    WorldFloodZone(
      id: 'jp_tokyo',
      name: 'Tokyo',
      country: 'Japan',
      basin: 'Tone & Arakawa Basin',
      center: LatLng(35.6762, 139.6503),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 300000,
      coreRadiusMeters: 115000,
    ),

    // Europe
    WorldFloodZone(
      id: 'uk_london',
      name: 'London',
      country: 'United Kingdom',
      basin: 'Thames Basin',
      center: LatLng(51.5072, -0.1276),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 320000,
      coreRadiusMeters: 120000,
    ),
    WorldFloodZone(
      id: 'nl_rotterdam',
      name: 'Rotterdam',
      country: 'Netherlands',
      basin: 'Rhine-Meuse Delta',
      center: LatLng(51.9244, 4.4777),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 260000,
      coreRadiusMeters: 100000,
    ),
    WorldFloodZone(
      id: 'it_venice',
      name: 'Venice',
      country: 'Italy',
      basin: 'Po Basin & Adriatic Lagoon',
      center: LatLng(45.4408, 12.3155),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 280000,
      coreRadiusMeters: 105000,
    ),
    WorldFloodZone(
      id: 'hu_budapest',
      name: 'Budapest',
      country: 'Hungary',
      basin: 'Danube Basin',
      center: LatLng(47.4979, 19.0402),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 320000,
      coreRadiusMeters: 120000,
    ),

    // Africa
    WorldFloodZone(
      id: 'eg_cairo',
      name: 'Cairo',
      country: 'Egypt',
      basin: 'Nile Delta',
      center: LatLng(30.0444, 31.2357),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 380000,
      coreRadiusMeters: 145000,
    ),
    WorldFloodZone(
      id: 'ng_lagos',
      name: 'Lagos',
      country: 'Nigeria',
      basin: 'Coastal Lagoon & Niger Basin',
      center: LatLng(6.5244, 3.3792),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 360000,
      coreRadiusMeters: 140000,
    ),
    WorldFloodZone(
      id: 'cd_kinshasa',
      name: 'Kinshasa',
      country: 'DR Congo',
      basin: 'Congo River Basin',
      center: LatLng(-4.4419, 15.2663),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 420000,
      coreRadiusMeters: 160000,
    ),
    WorldFloodZone(
      id: 'ke_nairobi',
      name: 'Nairobi',
      country: 'Kenya',
      basin: 'Tana & Athi River Basin',
      center: LatLng(-1.2921, 36.8219),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 340000,
      coreRadiusMeters: 130000,
    ),

    // North America
    WorldFloodZone(
      id: 'us_new_orleans',
      name: 'New Orleans',
      country: 'United States',
      basin: 'Mississippi Delta',
      center: LatLng(29.9511, -90.0715),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 400000,
      coreRadiusMeters: 150000,
    ),
    WorldFloodZone(
      id: 'us_houston',
      name: 'Houston',
      country: 'United States',
      basin: 'Buffalo Bayou & Gulf Coast',
      center: LatLng(29.7604, -95.3698),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 340000,
      coreRadiusMeters: 130000,
    ),
    WorldFloodZone(
      id: 'mx_mexico_city',
      name: 'Mexico City',
      country: 'Mexico',
      basin: 'Valley of Mexico Basin',
      center: LatLng(19.4326, -99.1332),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 340000,
      coreRadiusMeters: 130000,
    ),
    WorldFloodZone(
      id: 'ca_toronto',
      name: 'Toronto',
      country: 'Canada',
      basin: 'Great Lakes - St. Lawrence',
      center: LatLng(43.6532, -79.3832),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 380000,
      coreRadiusMeters: 145000,
    ),

    // South America
    WorldFloodZone(
      id: 'br_manaus',
      name: 'Manaus',
      country: 'Brazil',
      basin: 'Amazon Basin',
      center: LatLng(-3.1190, -60.0217),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 480000,
      coreRadiusMeters: 185000,
    ),
    WorldFloodZone(
      id: 'ar_buenos_aires',
      name: 'Buenos Aires',
      country: 'Argentina',
      basin: 'Rio de la Plata Basin',
      center: LatLng(-34.6037, -58.3816),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 420000,
      coreRadiusMeters: 160000,
    ),
    WorldFloodZone(
      id: 'co_bogota',
      name: 'Bogota',
      country: 'Colombia',
      basin: 'Magdalena Basin',
      center: LatLng(4.7110, -74.0721),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 340000,
      coreRadiusMeters: 130000,
    ),

    // Oceania
    WorldFloodZone(
      id: 'au_brisbane',
      name: 'Brisbane',
      country: 'Australia',
      basin: 'Brisbane River Basin',
      center: LatLng(-27.4705, 153.0260),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 420000,
      coreRadiusMeters: 160000,
    ),
    WorldFloodZone(
      id: 'nz_auckland',
      name: 'Auckland',
      country: 'New Zealand',
      basin: 'Waitemata Coastal Basin',
      center: LatLng(-36.8485, 174.7633),
      risk: FloodZoneRisk.low,
      outerRadiusMeters: 300000,
      coreRadiusMeters: 115000,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _zones = _seedZones.where((zone) => zone.country == 'India').toList();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<SheltersProvider>(context, listen: false).loadShelters();
      final mlProv = Provider.of<MlPredictionProvider>(context, listen: false);
      if (mlProv.gpsLatitude == null && !mlProv.isLoading) {
        mlProv.detectGpsAndPredict(switchToMyLocation: false);
      }
      final apiBase = Provider.of<AppStateProvider>(context, listen: false)
          .apiService.baseUrl;
      _loadIndiaRegions(apiBase).then((_) => _fetchGlobalFloodData());
    });
  }

  Future<void> _loadIndiaRegions(String apiBase) async {
    try {
      final base = Uri.parse(apiBase);
      final response = await http
          .get(base.replace(path: '/api/regions/', query: null))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return;
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final regions = payload['regions'] as List<dynamic>? ?? const [];
      final loaded = <WorldFloodZone>[];
      for (final item in regions.whereType<Map<String, dynamic>>()) {
        final lat = (item['latitude'] as num?)?.toDouble();
        final lon = (item['longitude'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;
        final state = (item['state'] ?? 'India').toString();
        loaded.add(WorldFloodZone(
          id: (item['id'] ?? '${lat}_$lon').toString(),
          name: (item['name'] ?? state).toString(),
          country: 'India',
          basin: '${item['district'] ?? item['name'] ?? 'District'}, $state',
          center: LatLng(lat, lon),
          risk: FloodZoneRisk.low,
        ));
      }
      if (loaded.isNotEmpty && mounted) {
        setState(() {
          _zones = loaded;
        });
      }
    } catch (_) {
      // Keep the bundled India-only seeds available when the catalog is offline.
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Live Global Flood & Weather Telemetry (Open-Meteo Forecast + GloFAS Flood)
  // ---------------------------------------------------------------------------
  FloodZoneRisk _classifyRisk({
    required double currentPrecip,
    required double dailyPrecip,
    double? riverDischarge,
    double? baselineDischarge,
  }) {
    final double? ratio =
        (riverDischarge != null &&
            baselineDischarge != null &&
            baselineDischarge > 0.05)
        ? riverDischarge / baselineDischarge
        : null;

    if (currentPrecip >= 7.5 ||
        dailyPrecip >= 25.0 ||
        (ratio != null && ratio >= 2.2)) {
      return FloodZoneRisk.high;
    }

    if (currentPrecip >= 1.0 ||
        dailyPrecip >= 5.0 ||
        (ratio != null && ratio >= 1.35)) {
      return FloodZoneRisk.medium;
    }

    return FloodZoneRisk.low;
  }

  FloodZoneRisk _classifyFromMlPrediction(MlFloodPredictionModel pred) {
    final cat = pred.riskCategory.toLowerCase();
    if (cat == 'severe' || cat == 'high' || pred.floodRiskScore >= 55) {
      return FloodZoneRisk.high;
    }
    if (cat == 'moderate' || pred.floodRiskScore >= 25) {
      return FloodZoneRisk.medium;
    }
    return FloodZoneRisk.low;
  }

  bool _isInsideIndia(LatLng point) {
    if (_pointInPolygon(_indiaOutline, point)) return true;
    return _northEastOutlines.any((outline) => _pointInPolygon(outline, point));
  }

  bool _pointInPolygon(List<LatLng> outline, LatLng point) {
    var inside = false;
    for (var i = 0, j = outline.length - 1;
        i < outline.length;
        j = i++) {
      final a = outline[i];
      final b = outline[j];
      final crosses = (a.latitude > point.latitude) !=
          (b.latitude > point.latitude);
      if (crosses &&
          point.longitude <
              (b.longitude - a.longitude) *
                      (point.latitude - a.latitude) /
                      (b.latitude - a.latitude) +
                  a.longitude) {
        inside = !inside;
      }
    }
    return inside;
  }

  double _distanceKm(LatLng a, LatLng b) =>
      const ll.Distance().as(ll.LengthUnit.Kilometer, a, b);

  List<_HexCell> _buildHexCells({
    List<MlFloodPredictionModel> predictions = const [],
  }) {
    final liveZones = _zones.where((zone) => zone.isLiveData).toList();
    final validPredictions = predictions.where((prediction) =>
        prediction.dataAvailable &&
        _isInsideIndia(LatLng(prediction.latitude, prediction.longitude))).toList();
    if (liveZones.isEmpty && validPredictions.isEmpty) return const [];
    const radiusLat = 0.25; // About 28 km per hexagon side.
    final rowStep = math.sqrt(3) * radiusLat;
    final radiusLon = radiusLat / math.cos(22 * math.pi / 180);
    final columnStep = radiusLon * 1.5;
    final cells = <_HexCell>[];
    var column = 0;
    for (var lon = 68.0; lon <= 97.6; lon += columnStep) {
      final latitudeOffset = column.isOdd ? rowStep / 2 : 0.0;
      for (var lat = 7.0 + latitudeOffset;
          lat <= 35.6;
          lat += rowStep) {
        final center = LatLng(lat, lon);
        if (!_isInsideIndia(center)) continue;
        final vertices = List<LatLng>.generate(6, (index) {
          final angle = index * math.pi / 3;
          return LatLng(
            center.latitude + radiusLat * math.sin(angle),
            center.longitude + radiusLon * math.cos(angle),
          );
        });
        if (vertices.where(_isInsideIndia).length < 3) continue;
        final nearest = liveZones.isEmpty
            ? null
            : liveZones.reduce((a, b) =>
                _distanceKm(a.center, center) <= _distanceKm(b.center, center)
                    ? a
                    : b);
        final nearestPrediction = validPredictions.isEmpty
            ? null
            : validPredictions.reduce((a, b) =>
                _distanceKm(LatLng(a.latitude, a.longitude), center) <=
                        _distanceKm(LatLng(b.latitude, b.longitude), center)
                    ? a
                    : b);
        final predictionIsLocal = nearestPrediction != null &&
            _distanceKm(
                  LatLng(nearestPrediction.latitude, nearestPrediction.longitude),
                  center,
                ) <=
                75;
        final risk = predictionIsLocal
            ? _classifyFromMlPrediction(nearestPrediction!)
            : nearest?.risk;
        if (risk == null) continue;
        cells.add(_HexCell(center, vertices, risk));
      }
      column++;
    }
    return cells;
  }

  List<Map<String, dynamic>> _parseBatchResponse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is List) {
      return decoded.whereType<Map<String, dynamic>>().toList();
    }
    if (decoded is Map<String, dynamic>) {
      return [decoded];
    }
    return [];
  }

  Future<void> _fetchGlobalFloodData() async {
    if (!mounted) return;
    setState(() {
      _isLoadingLive = true;
      _statusMessage = null;
    });

    final lats = _zones
        .map((z) => z.center.latitude.toStringAsFixed(4))
        .join(',');
    final lons = _zones
        .map((z) => z.center.longitude.toStringAsFixed(4))
        .join(',');

    final forecastUri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast'
      '?latitude=$lats&longitude=$lons'
      '&current=precipitation,rain,wind_speed_10m,wind_direction_10m,temperature_2m'
      '&daily=precipitation_sum&forecast_days=2&timezone=GMT',
    );
    final floodUri = Uri.parse(
      'https://flood-api.open-meteo.com/v1/flood'
      '?latitude=$lats&longitude=$lons'
      '&daily=river_discharge&past_days=14&forecast_days=2',
    );

    List<Map<String, dynamic>> forecastList = [];
    List<Map<String, dynamic>> floodList = [];
    bool anyLiveSuccess = false;

    try {
      final results = await Future.wait([
        http.get(forecastUri).timeout(const Duration(seconds: 12)),
        http.get(floodUri).timeout(const Duration(seconds: 12)),
      ]);

      if (results[0].statusCode == 200) {
        forecastList = _parseBatchResponse(results[0].body);
        anyLiveSuccess = forecastList.isNotEmpty;
      }
      if (results[1].statusCode == 200) {
        floodList = _parseBatchResponse(results[1].body);
        anyLiveSuccess = anyLiveSuccess || floodList.isNotEmpty;
      }
    } catch (_) {
      // Handle partial or offline gracefully below
    }

    if (!mounted) return;

    final updated = <WorldFloodZone>[];
    for (int i = 0; i < _zones.length; i++) {
      final base = _zones[i];
      double currentPrecip = base.currentPrecipMmH;
      double dailyPrecip = base.dailyPrecipMm;
      double windKmh = base.windSpeedKmh;
      double? windDirection = base.windDirectionDegrees;
      double? tempC = base.temperatureC;
      double? latestDischarge = base.riverDischargeM3s;
      double? baselineDischarge = base.baselineDischargeM3s;
      bool live = false;

      if (i < forecastList.length) {
        final curr = forecastList[i]['current'] as Map<String, dynamic>?;
        final daily = forecastList[i]['daily'] as Map<String, dynamic>?;
        if (curr != null) {
          currentPrecip =
              (curr['precipitation'] as num?)?.toDouble() ??
              (curr['rain'] as num?)?.toDouble() ??
              0.0;
          windKmh = (curr['wind_speed_10m'] as num?)?.toDouble() ?? 0.0;
          windDirection = (curr['wind_direction_10m'] as num?)?.toDouble();
          tempC = (curr['temperature_2m'] as num?)?.toDouble();
          live = true;
        }
        final precipSums = daily?['precipitation_sum'] as List<dynamic>?;
        if (precipSums != null && precipSums.isNotEmpty) {
          final values = precipSums
              .whereType<num>()
              .map((e) => e.toDouble())
              .toList();
          if (values.isNotEmpty) {
            dailyPrecip = values.reduce((a, b) => a > b ? a : b);
            live = true;
          }
        }
      }

      if (i < floodList.length) {
        final daily = floodList[i]['daily'] as Map<String, dynamic>?;
        final discharges = daily?['river_discharge'] as List<dynamic>?;
        if (discharges != null) {
          final valid = discharges
              .whereType<num>()
              .map((e) => e.toDouble())
              .toList();
          if (valid.isNotEmpty) {
            latestDischarge = valid.last;
            final baselineSlice = valid.length > 2
                ? valid.sublist(0, valid.length - 2)
                : valid;
            final sum = baselineSlice.fold<double>(0.0, (a, b) => a + b);
            baselineDischarge = sum / baselineSlice.length;
            live = true;
          }
        }
      }

      final risk = live
          ? _classifyRisk(
              currentPrecip: currentPrecip,
              dailyPrecip: dailyPrecip,
              riverDischarge: latestDischarge,
              baselineDischarge: baselineDischarge,
            )
          : base.risk;

      updated.add(
        base.copyWith(
          risk: risk,
          currentPrecipMmH: currentPrecip,
          dailyPrecipMm: dailyPrecip,
          windSpeedKmh: windKmh,
          windDirectionDegrees: windDirection,
          temperatureC: tempC,
          riverDischargeM3s: latestDischarge,
          baselineDischargeM3s: baselineDischarge,
          isLiveData: live,
        ),
      );
    }

    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    setState(() {
      _zones = updated;
      _isLoadingLive = false;
      if (anyLiveSuccess) {
        _lastUpdatedLabel = 'Updated $timeStr';
      } else {
        _statusMessage = 'Live flood feed unreachable — tap refresh to retry.';
      }
    });
  }

  Future<WorldFloodZone> _fetchSingleZone({
    required LatLng point,
    String? name,
    String? country,
    String? basin,
  }) async {
    final latStr = point.latitude.toStringAsFixed(4);
    final lonStr = point.longitude.toStringAsFixed(4);
    double currentPrecip = 0;
    double dailyPrecip = 0;
    double windKmh = 0;
    double? windDirection;
    double? tempC;
    double? latestDischarge;
    double? baselineDischarge;
    bool live = false;

    try {
      final results = await Future.wait([
        http
            .get(
              Uri.parse(
                'https://api.open-meteo.com/v1/forecast'
                '?latitude=$latStr&longitude=$lonStr'
                '&current=precipitation,rain,wind_speed_10m,wind_direction_10m,temperature_2m'
                '&daily=precipitation_sum&forecast_days=2&timezone=GMT',
              ),
            )
            .timeout(const Duration(seconds: 8)),
        http
            .get(
              Uri.parse(
                'https://flood-api.open-meteo.com/v1/flood'
                '?latitude=$latStr&longitude=$lonStr'
                '&daily=river_discharge&past_days=14&forecast_days=2',
              ),
            )
            .timeout(const Duration(seconds: 8)),
      ]);

      if (results[0].statusCode == 200) {
        final data = jsonDecode(results[0].body) as Map<String, dynamic>;
        final curr = data['current'] as Map<String, dynamic>?;
        final daily = data['daily'] as Map<String, dynamic>?;
        if (curr != null) {
          currentPrecip =
              (curr['precipitation'] as num?)?.toDouble() ??
              (curr['rain'] as num?)?.toDouble() ??
              0.0;
          windKmh = (curr['wind_speed_10m'] as num?)?.toDouble() ?? 0.0;
          windDirection = (curr['wind_direction_10m'] as num?)?.toDouble();
          tempC = (curr['temperature_2m'] as num?)?.toDouble();
          live = true;
        }
        final sums = daily?['precipitation_sum'] as List<dynamic>?;
        if (sums != null && sums.isNotEmpty) {
          final values = sums
              .whereType<num>()
              .map((e) => e.toDouble())
              .toList();
          if (values.isNotEmpty) {
            dailyPrecip = values.reduce((a, b) => a > b ? a : b);
            live = true;
          }
        }
      }

      if (results[1].statusCode == 200) {
        final data = jsonDecode(results[1].body) as Map<String, dynamic>;
        final daily = data['daily'] as Map<String, dynamic>?;
        final discharges = daily?['river_discharge'] as List<dynamic>?;
        if (discharges != null) {
          final valid = discharges
              .whereType<num>()
              .map((e) => e.toDouble())
              .toList();
          if (valid.isNotEmpty) {
            latestDischarge = valid.last;
            final baselineSlice = valid.length > 2
                ? valid.sublist(0, valid.length - 2)
                : valid;
            baselineDischarge =
                baselineSlice.fold<double>(0.0, (a, b) => a + b) /
                baselineSlice.length;
            live = true;
          }
        }
      }
    } catch (_) {}

    final risk = _classifyRisk(
      currentPrecip: currentPrecip,
      dailyPrecip: dailyPrecip,
      riverDischarge: latestDischarge,
      baselineDischarge: baselineDischarge,
    );

    return WorldFloodZone(
      id: 'tapped_${latStr}_$lonStr',
      name: name ?? 'Selected Location',
      country: country ?? 'India',
      basin: basin ?? '$latStr, $lonStr',
      center: point,
      risk: risk,
      outerRadiusMeters: 160000,
      coreRadiusMeters: 55000,
      currentPrecipMmH: currentPrecip,
      dailyPrecipMm: dailyPrecip,
      windSpeedKmh: windKmh,
      windDirectionDegrees: windDirection,
      temperatureC: tempC,
      riverDischargeM3s: latestDischarge,
      baselineDischargeM3s: baselineDischarge,
      isLiveData: live,
    );
  }

  Future<void> _handleMapTap(LatLng point) async {
    if (!_isInsideIndia(point)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hazard checks are available for India only.')),
      );
      return;
    }
    if (_isCheckingTap) return;
    setState(() => _isCheckingTap = true);

    final zone = await _fetchSingleZone(point: point);
    if (!mounted) return;

    setState(() {
      _tappedZone = zone;
      _isCheckingTap = false;
    });
    _showZoneDetailsSheet(context, zone);
  }

  Future<void> _searchWorldLocation(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return;

    // First check local monitored zones for instant match.
    final localMatches = _zones.where(
      (z) =>
          z.name.toLowerCase().contains(query.toLowerCase()) ||
          z.country.toLowerCase().contains(query.toLowerCase()) ||
          z.basin.toLowerCase().contains(query.toLowerCase()),
    );
    if (localMatches.isNotEmpty) {
      final zone = localMatches.first;
      await _moveCamera(_MapCamera(target: zone.center, zoom: 5.5));
      if (mounted) _showZoneDetailsSheet(context, zone);
      return;
    }

    setState(() => _isSearching = true);
    try {
      final res = await http
          .get(
            Uri.parse(
              'https://geocoding-api.open-meteo.com/v1/search'
              '?name=${Uri.encodeQueryComponent(query)}&count=1&language=en&format=json&countryCode=IN',
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final results = data['results'] as List<dynamic>?;
        if (results != null && results.isNotEmpty) {
          final first = results.first as Map<String, dynamic>;
          final lat = (first['latitude'] as num).toDouble();
          final lon = (first['longitude'] as num).toDouble();
          final name = (first['name'] ?? query).toString();
          final country = (first['country'] ?? '').toString();
          final admin1 = (first['admin1'] ?? '').toString();
          final target = LatLng(lat, lon);

          if (!_isInsideIndia(target)) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Search is limited to locations in India.')),
              );
            }
            return;
          }

          await _moveCamera(_MapCamera(target: target, zoom: 6.0));
          final zone = await _fetchSingleZone(
            point: target,
            name: name,
            country: 'India',
            basin: admin1.isEmpty ? 'Flood Risk Check' : '$admin1 Region',
          );
          if (!mounted) return;
          setState(() {
            _tappedZone = zone;
            _isSearching = false;
          });
          _showZoneDetailsSheet(context, zone);
          return;
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No location found for "$query".')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location search unavailable right now.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _moveCamera(_MapCamera position) async {
    try {
      _openStreetMapController.move(position.target, position.zoom);
    } catch (_) {
      // Ignore camera commands issued before the map has attached.
    }
  }

  Future<void> _zoomBy(double delta) async {
    try {
      final camera = _openStreetMapController.camera;
      _openStreetMapController.move(camera.center, camera.zoom + delta);
    } catch (_) {
      // The controller becomes available after the map's first frame.
    }
  }

  // ---------------------------------------------------------------------------
  // India-only equal-size hex cells and marker layers.
  // ---------------------------------------------------------------------------
  List<WorldFloodZone> get _visibleZones {
    if (_activeFilter == null) return _zones;
    return _zones.where((z) => z.risk == _activeFilter).toList();
  }

  int _countByRisk(List<_HexCell> cells, FloodZoneRisk risk) =>
      cells.where((cell) => cell.risk == risk).length;

  Widget _buildOpenStreetMap({
    required LatLng currentLocation,
    required String currentLocationName,
    required List<ShelterModel> shelters,
    required List<MlFloodPredictionModel> predictions,
    required List<_HexCell> hexCells,
  }) {
    final hexagons = <fm.Polygon>[];
    if (_showZones) {
      for (final cell in hexCells) {
        if (_activeFilter != null && cell.risk != _activeFilter) continue;
        hexagons.add(fm.Polygon(
          points: cell.points,
          color: cell.risk.color.withAlpha(72),
          borderColor: cell.risk.borderColor.withAlpha(190),
          borderStrokeWidth: 0.7,
        ));
      }
    }

    final markers = <fm.Marker>[];
    if (_showMarkers) {
      for (final zone in _visibleZones) {
        markers.add(
          fm.Marker(
            point: zone.center,
            width: 42,
            height: 42,
            child: IconButton(
              tooltip: '${zone.name}: ${zone.risk.label}',
              padding: EdgeInsets.zero,
              onPressed: () => _showZoneDetailsSheet(context, zone),
              icon: Icon(
                Icons.location_on_rounded,
                size: 36,
                color: zone.risk.color,
              ),
            ),
          ),
        );
      }
      if (_isInsideIndia(currentLocation)) {
        markers.add(fm.Marker(
          point: currentLocation,
          width: 42,
          height: 42,
          child: Tooltip(
            message: currentLocationName,
            child: const Icon(
              Icons.my_location_rounded,
              size: 27,
              color: Color(0xFF0284C7),
            ),
          ),
        ));
      }
      for (final prediction in predictions.where((p) =>
          p.dataAvailable &&
          _isInsideIndia(LatLng(p.latitude, p.longitude)))) {
        final risk = _classifyFromMlPrediction(prediction);
        if (_activeFilter != null && _activeFilter != risk) continue;
        markers.add(
          fm.Marker(
            point: LatLng(prediction.latitude, prediction.longitude),
            width: 38,
            height: 38,
            child: IconButton(
              tooltip: '${prediction.locationName}: ${risk.label}',
              padding: EdgeInsets.zero,
              onPressed: () => _showMlPredictionSheet(context, prediction),
              icon: Icon(Icons.water_drop_rounded, size: 28, color: risk.color),
            ),
          ),
        );
      }
      if (_showShelters) {
        for (final shelter in shelters.where((s) =>
            _isInsideIndia(LatLng(s.latitude, s.longitude)))) {
          markers.add(
            fm.Marker(
              point: LatLng(shelter.latitude, shelter.longitude),
              width: 30,
              height: 30,
              child: IconButton(
                tooltip: shelter.name,
                padding: EdgeInsets.zero,
                onPressed: () => _showShelterDetailsSheet(context, shelter),
                icon: ClipPath(
                  clipper: _HexagonClipper(),
                  child: Container(
                    color: const Color(0xFF0E7490),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.health_and_safety_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                ),
              ),
            ),
          );
        }
      }
    }
    if (_showWind) {
      for (final zone in _zones.where((z) => z.windDirectionDegrees != null)) {
        final direction = (zone.windDirectionDegrees! + 180) % 360;
        markers.add(fm.Marker(
          point: zone.center,
          width: 30,
          height: 30,
          child: Tooltip(
            message: 'Wind ${zone.windSpeedKmh.toStringAsFixed(0)} km/h',
            child: Transform.rotate(
              angle: direction * math.pi / 180,
              child: const Icon(Icons.navigation_rounded,
                  size: 20, color: Color(0xFF0F172A)),
            ),
          ),
        ));
      }
    }

    return fm.FlutterMap(
      mapController: _openStreetMapController,
      options: fm.MapOptions(
        initialCenter: const LatLng(22.9734, 78.6569),
        initialZoom: 4.2,
        minZoom: 4.2,
        maxZoom: 14,
        cameraConstraint: fm.CameraConstraint.contain(
          bounds: fm.LatLngBounds(
            const LatLng(6.4, 67.5),
            const LatLng(37.8, 98.0),
          ),
        ),
        onTap: (_, point) =>
            _handleMapTap(LatLng(point.latitude, point.longitude)),
      ),
      children: [
        fm.TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.jalkawach.app',
          maxZoom: 19,
        ),
        if (hexagons.isNotEmpty) fm.PolygonLayer(polygons: hexagons),
        if (markers.isNotEmpty) fm.MarkerLayer(markers: markers),
        const fm.RichAttributionWidget(
          attributions: [
            fm.TextSourceAttribution('© OpenStreetMap contributors'),
          ],
        ),
      ],
    );
  }

  // UI Build
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final mlProv = context.watch<MlPredictionProvider>();
    final sheltersProv = context.watch<SheltersProvider>();
    final shelters = sheltersProv.allShelters;
    final predictions = List<MlFloodPredictionModel>.from(
      mlProv.regionalPredictions,
    );
    final currentPrediction = mlProv.prediction;
    if (currentPrediction != null &&
        currentPrediction.dataAvailable &&
        !predictions.any((item) =>
            item.latitude == currentPrediction.latitude &&
            item.longitude == currentPrediction.longitude)) {
      predictions.add(currentPrediction);
    }
    final hexCells = _buildHexCells(predictions: predictions);

    final currentLocPoint =
        (mlProv.gpsLatitude != null && mlProv.gpsLongitude != null)
        ? LatLng(mlProv.gpsLatitude!, mlProv.gpsLongitude!)
        : LatLng(
            (appState.selectedLocation['latitude'] as num).toDouble(),
            (appState.selectedLocation['longitude'] as num).toDouble(),
          );

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'INDIA',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'India Flood Hazard Map',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            Text(
              _isLoadingLive
                  ? 'Loading India rainfall and river outlook...'
                  : 'Hexagons • Red: High • Yellow: Watch • Green: Lower risk',
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Live Flood Data',
            icon: _isLoadingLive
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.refresh_rounded),
            onPressed: _isLoadingLive ? null : _fetchGlobalFloodData,
          ),
          IconButton(
            tooltip: 'Map Layers & Type',
            icon: const Icon(Icons.layers_rounded),
            onPressed: () => _showLayerSheet(context),
          ),
          IconButton(
            tooltip: 'Toggle Legend',
            icon: Icon(
              _showLegend ? Icons.info_rounded : Icons.info_outline_rounded,
              color: _showLegend ? const Color(0xFF38BDF8) : Colors.white70,
            ),
            onPressed: () => setState(() => _showLegend = !_showLegend),
          ),
        ],
      ),
      body: Stack(
        children: [
          // OpenStreetMap works across web and mobile without a Google key.
          Positioned.fill(
            child: _buildOpenStreetMap(
              currentLocation: currentLocPoint,
              currentLocationName: appState.selectedLocation['name'].toString(),
              shelters: shelters,
              predictions: predictions,
              hexCells: hexCells,
            ),
          ),

          // 2. Top Search Bar + Risk Zone Filter Chips
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSearchBar(context),
                const SizedBox(height: 8),
                _buildRiskFilterStrip(hexCells),
                const SizedBox(height: 4),
                const Text(
                  'Hexagons follow the nearest live rainfall/river sample, or a nearby location prediction. Red is high, yellow is moderate, green is low.',
                  style: TextStyle(color: Colors.white, fontSize: 10.5, height: 1.2),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xE67C2D12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ],
                if (_isCheckingTap) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xE60F172A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF38BDF8),
                          ),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Checking live flood risk for tapped spot...',
                          style: TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 3. Floating Legend
          if (_showLegend)
            Positioned(bottom: 24, left: 12, child: _buildLegend()),

          // 4. Floating Map Navigation Controls
          Positioned(
            bottom: 24,
            right: 12,
            child: Column(
              children: [
                _buildControlBtn(
                  icon: Icons.my_location_rounded,
                  tooltip: 'Center on My Basin',
                  onTap: () => _moveCamera(
                    _MapCamera(target: currentLocPoint, zoom: 7.5),
                  ),
                ),
                const SizedBox(height: 8),
                _buildControlBtn(
                  icon: Icons.north_east_rounded,
                  tooltip: 'Focus Northeast India',
                  onTap: () => _moveCamera(
                    const _MapCamera(target: LatLng(25.1, 93.0), zoom: 5.8),
                  ),
                ),
                const SizedBox(height: 8),
                _buildControlBtn(
                  icon: Icons.center_focus_strong_rounded,
                  tooltip: 'India overview',
                  onTap: () => _moveCamera(_indiaCamera),
                ),
                const SizedBox(height: 8),
                _buildControlBtn(
                  icon: Icons.add_rounded,
                  tooltip: 'Zoom In',
                  onTap: () => _zoomBy(1),
                ),
                const SizedBox(height: 6),
                _buildControlBtn(
                  icon: Icons.remove_rounded,
                  tooltip: 'Zoom Out',
                  onTap: () => _zoomBy(-1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xF21E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF334155)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search an Indian city, district, or river basin...',
          hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Color(0xFF38BDF8),
          ),
          suffixIcon: _isSearching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                )
              : IconButton(
                  tooltip: 'Search',
                  icon: const Icon(
                    Icons.arrow_forward_rounded,
                    color: Color(0xFF38BDF8),
                  ),
                  onPressed: () => _searchWorldLocation(_searchController.text),
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
        onSubmitted: _searchWorldLocation,
      ),
    );
  }

  Widget _buildRiskFilterStrip(List<_HexCell> hexCells) {
    final redCount = _countByRisk(hexCells, FloodZoneRisk.high);
    final yellowCount = _countByRisk(hexCells, FloodZoneRisk.medium);
    final greenCount = _countByRisk(hexCells, FloodZoneRisk.low);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildFilterChip(
            label: 'All (${hexCells.length})',
            color: const Color(0xFF38BDF8),
            selected: _activeFilter == null,
            onTap: () => setState(() => _activeFilter = null),
          ),
          const SizedBox(width: 6),
          _buildFilterChip(
            label: 'High Risk ($redCount)',
            color: FloodZoneRisk.high.color,
            selected: _activeFilter == FloodZoneRisk.high,
            onTap: () => setState(
              () => _activeFilter = _activeFilter == FloodZoneRisk.high
                  ? null
                  : FloodZoneRisk.high,
            ),
          ),
          const SizedBox(width: 6),
          _buildFilterChip(
            label: 'Medium ($yellowCount)',
            color: FloodZoneRisk.medium.color,
            selected: _activeFilter == FloodZoneRisk.medium,
            onTap: () => setState(
              () => _activeFilter = _activeFilter == FloodZoneRisk.medium
                  ? null
                  : FloodZoneRisk.medium,
            ),
          ),
          const SizedBox(width: 6),
          _buildFilterChip(
            label: 'No Flood ($greenCount)',
            color: FloodZoneRisk.low.color,
            selected: _activeFilter == FloodZoneRisk.low,
            onTap: () => setState(
              () => _activeFilter = _activeFilter == FloodZoneRisk.low
                  ? null
                  : FloodZoneRisk.low,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color : const Color(0xEB0F172A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color, width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? Colors.white : color,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected && color == FloodZoneRisk.medium.color
                    ? const Color(0xFF0F172A)
                    : Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegend() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 235),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xF00F172A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF334155)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.layers_rounded,
                size: 14,
                color: Color(0xFF38BDF8),
              ),
              const SizedBox(width: 6),
              const Text(
                'FLOOD RISK ZONES',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _showLegend = false),
                child: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: Colors.white54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildLegendItem(
            FloodZoneRisk.high.color,
            'Red Zone — High Flood Risk',
            'Heavy rain / river surge',
          ),
          const SizedBox(height: 5),
          _buildLegendItem(
            FloodZoneRisk.medium.color,
            'Yellow Zone — Medium Risk',
            'Moderate rain / elevated flow',
          ),
          const SizedBox(height: 5),
          _buildLegendItem(
            FloodZoneRisk.low.color,
            'Green Zone — No Flood Risk',
            'Normal flow & dry conditions',
          ),
          const Divider(height: 12, color: Color(0xFF334155)),
          Text(
            _lastUpdatedLabel != null
                ? 'Weather-based estimate: Open-Meteo & GloFAS • $_lastUpdatedLabel'
                : 'Weather-based estimate via Open-Meteo.',
            style: const TextStyle(
              fontSize: 9.5,
              color: Color(0xFF94A3B8),
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 11,
          height: 11,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white70, width: 1),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControlBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xEE1E293B),
        borderRadius: BorderRadius.circular(12),
        elevation: 4,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom Sheets
  // ---------------------------------------------------------------------------
  void _showZoneDetailsSheet(BuildContext context, WorldFloodZone zone) {
    final ratio = zone.dischargeRatio;
    final indiaShelters = context.read<SheltersProvider>().allShelters.where(
      (shelter) => _isInsideIndia(LatLng(shelter.latitude, shelter.longitude)),
    );
    ShelterModel? nearestShelter;
    var nearestShelterDistance = double.infinity;
    for (final shelter in indiaShelters) {
      final distance = _distanceKm(
        zone.center,
        LatLng(shelter.latitude, shelter.longitude),
      );
      if (distance < nearestShelterDistance) {
        nearestShelter = shelter;
        nearestShelterDistance = distance;
      }
    }
    final selectedShelter = nearestShelterDistance <= 100 ? nearestShelter : null;
    final selectedShelterDistance = nearestShelterDistance;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${zone.name}, ${zone.country}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          zone.basin,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: zone.risk.color,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      zone.risk.label,
                      style: TextStyle(
                        color: zone.risk == FloodZoneRisk.medium
                            ? const Color(0xFF0F172A)
                            : Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: zone.risk.color.withAlpha(32),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: zone.risk.color.withAlpha(140)),
                ),
                child: Text(
                  zone.risk.summary,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricTile(
                      label: '24h Forecast Rain',
                      value: '${zone.dailyPrecipMm.toStringAsFixed(1)} mm',
                      icon: Icons.water_drop_rounded,
                      color: const Color(0xFF38BDF8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricTile(
                      label: 'Current Rain',
                      value: '${zone.currentPrecipMmH.toStringAsFixed(1)} mm/h',
                      icon: Icons.grain_rounded,
                      color: const Color(0xFF60A5FA),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricTile(
                      label: 'River Discharge',
                      value: zone.riverDischargeM3s != null
                          ? '${zone.riverDischargeM3s!.toStringAsFixed(1)} m³/s'
                          : 'N/A',
                      icon: Icons.waves_rounded,
                      color: zone.risk.color,
                      subtitle: ratio != null
                          ? '${ratio.toStringAsFixed(2)}× 14d avg'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricTile(
                      label: 'Wind Speed',
                      value: '${zone.windSpeedKmh.toStringAsFixed(0)} km/h',
                      icon: Icons.air_rounded,
                      color: const Color(0xFF94A3B8),
                      subtitle: zone.temperatureC != null
                          ? '${zone.temperatureC!.toStringAsFixed(1)}°C'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (selectedShelter != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF164E63),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF0891B2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('NEAREST LISTED SHELTER', style: TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w800,
                        letterSpacing: 0.5, color: Color(0xFF67E8F9),
                      )),
                      const SizedBox(height: 4),
                      Text(selectedShelter.name, style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white,
                      )),
                      Text(
                        '${selectedShelterDistance.toStringAsFixed(1)} km • ${selectedShelter.district}, ${selectedShelter.state}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFFCFFAFE)),
                      ),
                      const SizedBox(height: 3),
                      const Text('Confirm access and current availability with local authorities before traveling.',
                        style: TextStyle(fontSize: 10.5, color: Color(0xFFBAE6FD))),
                    ],
                  ),
                )
              else
                const Text('No shelter is listed near this hexagon.', style: TextStyle(
                  fontSize: 11, color: Color(0xFFCBD5E1),
                )),
              const SizedBox(height: 10),
              Text(
                zone.isLiveData
                    ? 'Source: Open-Meteo Forecast & GloFAS River Discharge API. This is a weather-based model estimate. Follow official government alerts.'
                    : 'Waiting for live Open-Meteo data. Tap refresh to update.',
                style: const TextStyle(
                  fontSize: 10.5,
                  color: Color(0xFF94A3B8),
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF475569)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _moveCamera(_MapCamera(target: zone.center, zoom: 7.5));
                      },
                      icon: const Icon(Icons.zoom_in_rounded, size: 18),
                      label: const Text('Zoom to Zone'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _fetchGlobalFloodData();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Refresh'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    String? subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              style: const TextStyle(fontSize: 10, color: Color(0xFFCBD5E1)),
            ),
        ],
      ),
    );
  }

  void _showLayerSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'OpenStreetMap Layers',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Base map © OpenStreetMap contributors',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                  ),
                  const Divider(height: 22, color: Color(0xFF334155)),
                  SwitchListTile(
                    title: const Text(
                      'Flood Risk Hexagons',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    subtitle: const Text(
                      'Equal-size cells: Red (High), Yellow (Watch), Green (Lower)',
                      style: TextStyle(color: Color(0xFF94A3B8)),
                    ),
                    value: _showZones,
                    activeThumbColor: const Color(0xFFDC2626),
                    onChanged: (val) {
                      setSheetState(() => _showZones = val);
                      setState(() => _showZones = val);
                    },
                  ),
                  SwitchListTile(
                    title: const Text(
                      'Risk Zone Pins',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    subtitle: const Text(
                      'Color-coded markers for monitored basins',
                      style: TextStyle(color: Color(0xFF94A3B8)),
                    ),
                    value: _showMarkers,
                    activeThumbColor: const Color(0xFFEAB308),
                    onChanged: (val) {
                      setSheetState(() => _showMarkers = val);
                      setState(() => _showMarkers = val);
                    },
                  ),
                  SwitchListTile(
                    title: const Text(
                      'Verified Relief Shelters',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    subtitle: const Text(
                      'Show emergency shelter locations',
                      style: TextStyle(color: Color(0xFF94A3B8)),
                    ),
                    value: _showShelters,
                    activeThumbColor: const Color(0xFF06B6D4),
                    onChanged: (val) {
                      setSheetState(() => _showShelters = val);
                      setState(() => _showShelters = val);
                    },
                  ),
                  SwitchListTile(
                    title: const Text(
                      'Wind Direction',
                      style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                    subtitle: const Text(
                      'Arrows show forecast wind movement at monitored districts',
                      style: TextStyle(color: Color(0xFF94A3B8)),
                    ),
                    value: _showWind,
                    activeThumbColor: const Color(0xFF64748B),
                    onChanged: (val) {
                      setSheetState(() => _showWind = val);
                      setState(() => _showWind = val);
                    },
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showLocationDetailsSheet(
    BuildContext context,
    String name,
    String subtitle,
    String basin,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFF38BDF8),
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '$subtitle • $basin',
              style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showShelterDetailsSheet(BuildContext context, ShelterModel shelter) {
    final contactsProv = Provider.of<ContactsProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              shelter.name,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${shelter.district}, ${shelter.state}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 12),
            Text(
              'Available Beds: ${shelter.availableBeds} / ${shelter.capacityPeople}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      final launched = await contactsProv.makePhoneCall(
                        shelter.contactPhone,
                      );
                      if (!launched && context.mounted) {
                        await Clipboard.setData(
                          ClipboardData(text: shelter.contactPhone),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Shelter number ${shelter.contactPhone} copied.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.call_rounded),
                    label: const Text('Call Shelter'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF475569)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showMlPredictionSheet(
    BuildContext context,
    MlFloodPredictionModel pred,
  ) {
    final risk = _classifyFromMlPrediction(pred);
    final f = pred.featuresUsed;

    String shownInput(String key, int digits, String unit) {
      final value = f[key];
      if (value == null || pred.imputedFields.contains(key)) {
        return 'model median';
      }
      return '${value.toStringAsFixed(digits)} $unit';
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    pred.locationName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: risk.color.withAlpha(35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${risk.label} (${pred.floodRiskScore.toStringAsFixed(1)}/100)',
                    style: TextStyle(
                      color: risk.borderColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Coords: ${pred.latitude.toStringAsFixed(4)}, ${pred.longitude.toStringAsFixed(4)} • Unofficial ML Estimate (24h)',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 10),
            if (pred.dataAvailable)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rain Today: ${shownInput('precipitation_sum', 1, 'mm')} • '
                    '7-Day: ${shownInput('precip_7d_sum', 1, 'mm')} • '
                    'River: ${shownInput('river_discharge', 2, 'm³/s')}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF334155),
                    ),
                  ),
                  if (pred.imputedFields.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'No live reading for ${pred.imputedFields.join(', ')}; model median used.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ],
                ],
              )
            else
              Text(
                pred.error ?? 'Environmental data unavailable.',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFFDC2626),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HexagonClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final angle = -math.pi / 2 + i * math.pi / 3;
      final point = Offset(
        size.width / 2 + size.width / 2 * math.cos(angle),
        size.height / 2 + size.height / 2 * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
