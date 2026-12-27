class OfficialAdvisoryModel {
  final String id;
  final String title;
  final String area;
  final String severity;
  final String message;
  final String? effectiveStartTime;
  final String? effectiveEndTime;
  final String source;

  OfficialAdvisoryModel({
    required this.id,
    required this.title,
    required this.area,
    required this.severity,
    required this.message,
    this.effectiveStartTime,
    this.effectiveEndTime,
    required this.source,
  });

  factory OfficialAdvisoryModel.fromJson(Map<String, dynamic> json) {
    return OfficialAdvisoryModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Official Advisory').toString(),
      area: (json['area'] ?? 'India').toString(),
      severity: (json['severity'] ?? 'Advisory').toString(),
      message: (json['message'] ?? '').toString(),
      effectiveStartTime: json['effective_start_time']?.toString(),
      effectiveEndTime: json['effective_end_time']?.toString(),
      source: (json['source'] ?? 'NDMA Sachet (CAP)').toString(),
    );
  }
}

class LocationSearchResult {
  final String name;
  final String displayName;
  final String district;
  final String state;
  final double latitude;
  final double longitude;

  LocationSearchResult({
    required this.name,
    required this.displayName,
    required this.district,
    required this.state,
    required this.latitude,
    required this.longitude,
  });

  factory LocationSearchResult.fromJson(Map<String, dynamic> json) {
    return LocationSearchResult(
      name: (json['name'] ?? '').toString(),
      displayName: (json['display_name'] ?? json['name'] ?? '').toString(),
      district: (json['district'] ?? json['name'] ?? '').toString(),
      state: (json['state'] ?? '').toString(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }
}

class SavedLocationItem {
  final int id;
  final String name;
  final String district;
  final String state;
  final double latitude;
  final double longitude;
  final bool isFavorite;

  SavedLocationItem({
    required this.id,
    required this.name,
    required this.district,
    required this.state,
    required this.latitude,
    required this.longitude,
    required this.isFavorite,
  });

  factory SavedLocationItem.fromJson(Map<String, dynamic> json) {
    return SavedLocationItem(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      district: (json['district'] ?? '').toString(),
      state: (json['state'] ?? '').toString(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      isFavorite: json['is_favorite'] == true,
    );
  }

  Map<String, dynamic> toPredictPayload() => {
        'id': id,
        'name': name,
        'district': district,
        'state': state,
        'latitude': latitude,
        'longitude': longitude,
        'is_favorite': isFavorite,
      };
}

class MlFloodPredictionModel {
  final int? savedId;
  final bool isFavorite;
  final double latitude;
  final double longitude;
  final String locationName;
  final String city;
  final String district;
  final String state;
  final double floodRiskScore;
  final double floodProbability;
  final String riskCategory;
  final String predictionTimestamp;
  final String observationDate;
  final String forecastHorizon;
  final String estimateType;
  final bool withinTrainingCoverage;
  final String? nearestTrainedDistrict;
  final double? coverageDistanceKm;
  final String coverageNote;
  final bool dataAvailable;
  final List<String> missingFields;
  final List<String> imputedFields;
  final Map<String, dynamic> sources;
  final Map<String, double> featuresUsed;
  final bool officialAdvisoriesAvailable;
  final List<OfficialAdvisoryModel> officialAdvisories;
  final String prototypeDisclaimer;
  final String? error;

  MlFloodPredictionModel({
    this.savedId,
    this.isFavorite = false,
    required this.latitude,
    required this.longitude,
    required this.locationName,
    required this.city,
    required this.district,
    required this.state,
    required this.floodRiskScore,
    required this.floodProbability,
    required this.riskCategory,
    required this.predictionTimestamp,
    required this.observationDate,
    required this.forecastHorizon,
    required this.estimateType,
    required this.withinTrainingCoverage,
    this.nearestTrainedDistrict,
    this.coverageDistanceKm,
    required this.coverageNote,
    required this.dataAvailable,
    required this.missingFields,
    this.imputedFields = const [],
    required this.sources,
    required this.featuresUsed,
    required this.officialAdvisoriesAvailable,
    required this.officialAdvisories,
    required this.prototypeDisclaimer,
    this.error,
  });

  factory MlFloodPredictionModel.fromJson(Map<String, dynamic> json) {
    final availMap = (json['data_availability_status'] as Map<String, dynamic>?) ?? {};
    final locMap = (json['location'] as Map<String, dynamic>?) ?? {};
    final covMap = (json['training_coverage'] as Map<String, dynamic>?) ?? {};
    final advMap = (json['official_advisories'] as Map<String, dynamic>?) ?? {};
    final rawFeatures = (json['features_used'] as Map<String, dynamic>?) ?? {};
    final parsedFeatures = <String, double>{};
    rawFeatures.forEach((key, value) {
      if (value is num) {
        parsedFeatures[key] = value.toDouble();
      }
    });

    final advList = ((advMap['advisories'] as List<dynamic>?) ?? [])
        .whereType<Map<String, dynamic>>()
        .map(OfficialAdvisoryModel.fromJson)
        .toList();

    return MlFloodPredictionModel(
      savedId: json['id'] is num ? (json['id'] as num).toInt() : null,
      isFavorite: json['is_favorite'] == true,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      locationName: (locMap['name'] ?? 'Unknown Location').toString(),
      city: (locMap['city'] ?? '').toString(),
      district: (locMap['district'] ?? '').toString(),
      state: (locMap['state'] ?? '').toString(),
      floodRiskScore: (json['flood_risk_score'] as num?)?.toDouble() ?? 0.0,
      floodProbability: (json['flood_probability'] as num?)?.toDouble() ?? 0.0,
      riskCategory: (json['risk_category'] ?? 'Unavailable').toString(),
      predictionTimestamp: (json['prediction_timestamp'] ?? '').toString(),
      observationDate: (json['observation_date'] ?? '').toString(),
      forecastHorizon: (json['forecast_horizon'] ?? '24 hours (next day)').toString(),
      estimateType: (json['estimate_type'] ?? 'unofficial_model_estimate').toString(),
      withinTrainingCoverage: covMap['within_training_coverage'] == true,
      nearestTrainedDistrict: covMap['nearest_trained_district']?.toString(),
      coverageDistanceKm: (covMap['distance_km'] as num?)?.toDouble(),
      coverageNote: (covMap['coverage_note'] ?? '').toString(),
      dataAvailable: availMap['available'] == true,
      missingFields: ((availMap['missing_fields'] as List<dynamic>?) ?? [])
          .map((e) => e.toString())
          .toList(),
      imputedFields: ((availMap['imputed_fields'] as List<dynamic>?) ?? [])
          .map((e) => e.toString())
          .toList(),
      sources: (availMap['sources'] as Map<String, dynamic>?) ?? {},
      featuresUsed: parsedFeatures,
      officialAdvisoriesAvailable: advMap['available'] == true,
      officialAdvisories: advList,
      prototypeDisclaimer: (json['prototype_disclaimer'] ??
              'Unofficial estimate trained with proxy non-flood labels.')
          .toString(),
      error: json['error']?.toString(),
    );
  }

  bool get isHighOrSevere {
    if (!dataAvailable) return false;
    final cat = riskCategory.toLowerCase();
    return cat == 'high' || cat == 'severe' || floodRiskScore >= 50.0;
  }
}
