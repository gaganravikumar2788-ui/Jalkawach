import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../core/constants/app_constants.dart';
import '../core/services/api_service.dart';
import '../models/ml_flood_prediction_model.dart';

enum MonitoringMode { myLocation, exploreRegions }

class ExperimentalRiskNotification {
  final String key;
  final String locationName;
  final String state;
  final double riskScore;
  final String riskCategory;
  final String timestamp;
  final bool isFromSavedLocation;

  ExperimentalRiskNotification({
    required this.key,
    required this.locationName,
    required this.state,
    required this.riskScore,
    required this.riskCategory,
    required this.timestamp,
    required this.isFromSavedLocation,
  });
}

class MlPredictionProvider extends ChangeNotifier {
  final ApiService apiService;

  MonitoringMode _mode = MonitoringMode.myLocation;

  // Separate GPS state (never overwritten by Explore Regions)
  double? _gpsLatitude;
  double? _gpsLongitude;
  MlFloodPredictionModel? _myLocationPrediction;
  bool _isLoadingMyLocation = false;
  bool _permissionDenied = false;
  String? _myLocationError;
  List<String> _myLocationMissingFields = [];
  String? _gpsStatusNote;
  bool _isUsingFallbackLocation = false;

  // Separate Explore Regions state
  double? _exploreLatitude;
  double? _exploreLongitude;
  String? _exploreLabel;
  String? _exploreState;
  String? _exploreDistrict;
  MlFloodPredictionModel? _explorePrediction;
  bool _isLoadingExplore = false;
  String? _exploreError;
  List<String> _exploreMissingFields = [];

  // Location Search
  List<LocationSearchResult> _searchResults = [];
  bool _isSearching = false;
  bool _hasSearched = false;
  String? _searchError;
  int _exploreRequestId = 0;
  int _myLocationRequestId = 0;
  int _searchRequestId = 0;

  // Flood-Prone Regions catalog (9 states)
  List<String> _availableStates = [];
  List<Map<String, dynamic>> _regionCatalog = [];
  String? _selectedRegionState;

  // Regional Risk Dashboard (saved/monitored locations)
  List<SavedLocationItem> _savedLocations = [];
  List<MlFloodPredictionModel> _regionalPredictions = [];
  bool _isLoadingRegional = false;
  String? _regionalError;
  bool _sortByRiskDescending = true;

  // Official NDMA advisories (separate from ML estimates)
  bool _officialAdvisoriesAvailable = false;
  List<OfficialAdvisoryModel> _officialAdvisories = [];
  String? _officialAdvisoriesError;

  // Deduplicated experimental high-risk notifications
  final Set<String> _notifiedKeys = {};
  final List<ExperimentalRiskNotification> _experimentalNotifications = [];

  MlPredictionProvider({required this.apiService});

  // Mode & Active Getters
  MonitoringMode get mode => _mode;
  bool get isMyLocationMode => _mode == MonitoringMode.myLocation;

  double? get gpsLatitude => _gpsLatitude;
  double? get gpsLongitude => _gpsLongitude;
  MlFloodPredictionModel? get myLocationPrediction => _myLocationPrediction;
  MlFloodPredictionModel? get explorePrediction => _explorePrediction;

  MlFloodPredictionModel? get prediction =>
      isMyLocationMode ? _myLocationPrediction : _explorePrediction;
  bool get isLoading =>
      isMyLocationMode ? _isLoadingMyLocation : _isLoadingExplore;
  bool get permissionDenied => isMyLocationMode ? _permissionDenied : false;
  String? get errorMessage =>
      isMyLocationMode ? _myLocationError : _exploreError;
  List<String> get missingFields =>
      isMyLocationMode ? _myLocationMissingFields : _exploreMissingFields;
  String? get gpsStatusNote => _gpsStatusNote;
  bool get isUsingFallbackLocation => _isUsingFallbackLocation;

  double? get lastLatitude =>
      isMyLocationMode ? _gpsLatitude : _exploreLatitude;
  double? get lastLongitude =>
      isMyLocationMode ? _gpsLongitude : _exploreLongitude;
  String get locationSourceLabel => isMyLocationMode
      ? (_myLocationPrediction?.locationName ?? 'My GPS Location')
      : (_exploreLabel ?? _explorePrediction?.locationName ?? 'Explore Region');

  // Search Getters
  List<LocationSearchResult> get searchResults => _searchResults;
  bool get isSearching => _isSearching;
  bool get hasSearched => _hasSearched;
  String? get searchError => _searchError;

  // Flood-Prone Regions Getters
  List<String> get availableStates => _availableStates;
  List<Map<String, dynamic>> get regionCatalog => _regionCatalog;
  String? get selectedRegionState => _selectedRegionState;

  // Regional Risk Dashboard Getters
  List<SavedLocationItem> get savedLocations => _savedLocations;
  bool get isLoadingRegional => _isLoadingRegional;
  String? get regionalError => _regionalError;
  bool get sortByRiskDescending => _sortByRiskDescending;

  List<MlFloodPredictionModel> get regionalPredictions {
    final list = List<MlFloodPredictionModel>.from(_regionalPredictions);
    if (_sortByRiskDescending) {
      list.sort((a, b) {
        if (a.dataAvailable != b.dataAvailable) {
          return a.dataAvailable ? -1 : 1;
        }
        return b.floodRiskScore.compareTo(a.floodRiskScore);
      });
    } else {
      list.sort((a, b) {
        if (a.isFavorite != b.isFavorite) {
          return a.isFavorite ? -1 : 1;
        }
        return a.locationName.compareTo(b.locationName);
      });
    }
    return list;
  }

  // Official Advisories & Experimental Notifications Getters
  bool get officialAdvisoriesAvailable => _officialAdvisoriesAvailable;
  List<OfficialAdvisoryModel> get officialAdvisories => _officialAdvisories;
  String? get officialAdvisoriesError => _officialAdvisoriesError;
  List<ExperimentalRiskNotification> get experimentalNotifications =>
      List.unmodifiable(_experimentalNotifications);

  void setMode(MonitoringMode newMode) {
    if (_mode == newMode) return;
    _mode = newMode;
    notifyListeners();
  }

  void toggleSortOrder() {
    _sortByRiskDescending = !_sortByRiskDescending;
    notifyListeners();
  }

  void _recordHighRiskNotification(
    MlFloodPredictionModel model, {
    required bool isFromSavedLocation,
  }) {
    if (!model.dataAvailable || !model.isHighOrSevere) return;
    final key =
        '${model.locationName}_${model.observationDate}_${model.riskCategory}';
    if (_notifiedKeys.contains(key)) return;
    _notifiedKeys.add(key);
    _experimentalNotifications.insert(
      0,
      ExperimentalRiskNotification(
        key: key,
        locationName: model.locationName,
        state: model.state,
        riskScore: model.floodRiskScore,
        riskCategory: model.riskCategory,
        timestamp: model.predictionTimestamp,
        isFromSavedLocation: isFromSavedLocation,
      ),
    );
  }

  /// My Location mode:
  /// - Web: calls getCurrentPosition() directly ONCE (avoids geolocator_web's
  ///   requestPermission() double-prompt and false deniedForever on timeouts).
  /// - Mobile: checks GPS service & permission, uses instant getLastKnownPosition()
  ///   first, then refines with a live fix.
  /// Publishes GPS coordinates immediately before awaiting backend prediction.
  Future<void> detectGpsAndPredict({bool switchToMyLocation = true}) async {
    if (switchToMyLocation) {
      _mode = MonitoringMode.myLocation;
    }
    _isLoadingMyLocation = true;
    _permissionDenied = false;
    _myLocationError = null;
    _myLocationMissingFields = [];
    _gpsStatusNote = null;
    _isUsingFallbackLocation = false;
    notifyListeners();

    bool usedInstantFix = false;

    try {
      if (kIsWeb) {
        // Ask the browser for location once, but don't let a dismissed or
        // unanswered permission prompt keep the dashboard loading forever.
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 8),
          ),
        ).timeout(const Duration(seconds: 9));

        _gpsLatitude = position.latitude;
        _gpsLongitude = position.longitude;
        _permissionDenied = false;
        _isUsingFallbackLocation = false;
        _gpsStatusNote = null;
        notifyListeners();

        await _fetchMyLocationPrediction(_gpsLatitude!, _gpsLongitude!);
        return;
      }

      // Mobile / Desktop native path
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        await _useFallbackLocation(
          'Location services are turned off. Enable GPS in settings.',
          denied: true,
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        await _useFallbackLocation(
          permission == LocationPermission.deniedForever
              ? 'Location permission is blocked. Allow it in App Settings.'
              : 'Location permission denied. Tap Retry GPS to allow access.',
          denied: true,
        );
        return;
      }

      // Instant cached GPS fix on Android/iOS (no waiting).
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null) {
          _gpsLatitude = lastKnown.latitude;
          _gpsLongitude = lastKnown.longitude;
          _gpsStatusNote = 'GPS acquired (updating accuracy...)';
          _isUsingFallbackLocation = false;
          usedInstantFix = true;
          notifyListeners();
          // Don't block fresh GPS fetch behind backend call
          _fetchMyLocationPrediction(_gpsLatitude!, _gpsLongitude!);
        }
      } catch (_) {
        // Ignore if platform does not support getLastKnownPosition
      }

      // Fresh GPS fix (realistic 15s timeout for cold fix).
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );

      final bool coordsMoved =
          _gpsLatitude == null ||
          _gpsLongitude == null ||
          (position.latitude - _gpsLatitude!).abs() > 0.005 ||
          (position.longitude - _gpsLongitude!).abs() > 0.005;

      _gpsLatitude = position.latitude;
      _gpsLongitude = position.longitude;
      _gpsStatusNote = null;
      _isUsingFallbackLocation = false;
      notifyListeners();

      if (!usedInstantFix || coordsMoved) {
        await _fetchMyLocationPrediction(_gpsLatitude!, _gpsLongitude!);
      } else {
        _isLoadingMyLocation = false;
        notifyListeners();
      }
    } on PermissionDeniedException {
      await _useFallbackLocation(
        'Location permission denied. Allow location access in browser/device settings.',
        denied: true,
      );
    } on LocationServiceDisabledException {
      await _useFallbackLocation(
        'Location services are turned off. Enable GPS and tap Retry.',
        denied: true,
      );
    } catch (e) {
      debugPrint('GPS fetch error ($e)');
      if (usedInstantFix) {
        _gpsStatusNote = 'Using last-known GPS location.';
        _isLoadingMyLocation = false;
        notifyListeners();
      } else {
        await _useFallbackLocation(
          'Could not get a GPS fix. Showing Patna, Bihar until you choose an area or retry GPS.',
          denied: false,
        );
      }
    }
  }

  /// Opens device app or location settings (mobile/desktop only).
  Future<void> openLocationOrAppSettings() async {
    if (kIsWeb) return;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        await Geolocator.openLocationSettings();
      } else {
        await Geolocator.openAppSettings();
      }
    } catch (_) {}
  }

  Future<void> _useFallbackLocation(String note, {required bool denied}) async {
    final fallback = AppConstants.predefinedLocations.first;
    _permissionDenied = denied;
    _isUsingFallbackLocation = true;
    _gpsStatusNote = note;
    _gpsLatitude = (fallback['latitude'] as num).toDouble();
    _gpsLongitude = (fallback['longitude'] as num).toDouble();
    await _fetchMyLocationPrediction(_gpsLatitude!, _gpsLongitude!);
  }

  Future<void> _fetchMyLocationPrediction(double lat, double lon) async {
    final int reqId = ++_myLocationRequestId;
    _isLoadingMyLocation = true;
    _myLocationError = null;
    _myLocationMissingFields = [];
    notifyListeners();

    try {
      final result = await apiService.predictFlood24h(lat, lon);
      if (reqId != _myLocationRequestId) return; // Ignore stale response
      _myLocationPrediction = result;
      _recordHighRiskNotification(result, isFromSavedLocation: false);
    } on FloodPredictionException catch (e) {
      if (reqId != _myLocationRequestId) return;
      _myLocationPrediction = null;
      _myLocationMissingFields = e.missingFields;
      _myLocationError = e.message;
    } catch (_) {
      if (reqId != _myLocationRequestId) return;
      _myLocationPrediction = null;
      _myLocationError =
          'Unable to fetch live flood risk right now. Please try again.';
    } finally {
      if (reqId == _myLocationRequestId) {
        _isLoadingMyLocation = false;
        notifyListeners();
      }
    }
  }

  /// Explore Regions mode: fetch prediction for a remote location without overwriting GPS.
  Future<void> exploreLocation({
    required double latitude,
    required double longitude,
    String? name,
    String? state,
    String? district,
  }) async {
    final int reqId = ++_exploreRequestId;
    _mode = MonitoringMode.exploreRegions;
    _exploreLatitude = latitude;
    _exploreLongitude = longitude;
    _exploreLabel = name;
    _exploreState = state;
    _exploreDistrict = district;
    if (state != null && state.isNotEmpty) {
      _selectedRegionState = state;
    }
    // Clear previous location's prediction while loading
    _explorePrediction = null;
    _isLoadingExplore = true;
    _exploreError = null;
    _exploreMissingFields = [];
    notifyListeners();

    try {
      final result = await apiService.predictFlood24h(
        latitude,
        longitude,
        name: name,
        state: state,
        district: district,
      );
      if (reqId != _exploreRequestId) return; // Ignore stale response
      _explorePrediction = result;
      _recordHighRiskNotification(result, isFromSavedLocation: false);
    } on FloodPredictionException catch (e) {
      if (reqId != _exploreRequestId) return;
      _explorePrediction = null;
      _exploreMissingFields = e.missingFields;
      _exploreError = e.message;
    } catch (_) {
      if (reqId != _exploreRequestId) return;
      _explorePrediction = null;
      _exploreError = 'Unable to fetch flood risk for selected region.';
    } finally {
      if (reqId == _exploreRequestId) {
        _isLoadingExplore = false;
        notifyListeners();
      }
    }
  }

  /// Refresh whichever mode is currently active.
  Future<void> refreshPrediction() async {
    if (isMyLocationMode) {
      if (_gpsLatitude != null && _gpsLongitude != null) {
        await _fetchMyLocationPrediction(_gpsLatitude!, _gpsLongitude!);
      } else {
        await detectGpsAndPredict();
      }
    } else if (_exploreLatitude != null && _exploreLongitude != null) {
      await exploreLocation(
        latitude: _exploreLatitude!,
        longitude: _exploreLongitude!,
        name: _exploreLabel,
        state: _exploreState,
        district: _exploreDistrict,
      );
    }
  }

  Future<void> searchIndianLocations(String query) async {
    final trimmed = query.trim();
    final int reqId = ++_searchRequestId;
    if (trimmed.length < 2) {
      _searchResults = [];
      _hasSearched = false;
      _isSearching = false;
      _searchError = null;
      notifyListeners();
      return;
    }
    _isSearching = true;
    _hasSearched = false;
    _searchError = null;
    notifyListeners();
    try {
      final results = await apiService.searchLocations(trimmed);
      if (reqId != _searchRequestId) return;
      _searchResults = results;
      _hasSearched = true;
    } catch (e) {
      if (reqId != _searchRequestId) return;
      _searchResults = [];
      _hasSearched = true;
      _searchError = 'Location search failed. Please check your connection.';
    } finally {
      if (reqId == _searchRequestId) {
        _isSearching = false;
        notifyListeners();
      }
    }
  }

  void clearSearch() {
    _searchRequestId++;
    _searchResults = [];
    _hasSearched = false;
    _isSearching = false;
    _searchError = null;
    notifyListeners();
  }

  void selectRegionState(String state) {
    _selectedRegionState = state;
    notifyListeners();
  }

  Future<void> loadFloodProneRegionsCatalog({String? state}) async {
    try {
      final data = await apiService.fetchFloodProneRegions(state: state);
      _availableStates = ((data['states'] as List<dynamic>?) ?? [])
          .map((e) => e.toString())
          .toList();
      _regionCatalog = ((data['regions'] as List<dynamic>?) ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();
      _selectedRegionState = state;
      notifyListeners();
    } catch (_) {
      // Keep existing catalog if transient error
    }
  }

  Future<void> loadSavedAndRegionalPredictions() async {
    _isLoadingRegional = true;
    _regionalError = null;
    notifyListeners();

    try {
      _savedLocations = await apiService.fetchSavedLocations();
      if (_savedLocations.isEmpty) {
        _regionalPredictions = [];
      } else {
        final payload = _savedLocations
            .map((e) => e.toPredictPayload())
            .toList();
        _regionalPredictions = await apiService.predictMultipleLocations(
          payload,
        );
        for (final pred in _regionalPredictions) {
          _recordHighRiskNotification(pred, isFromSavedLocation: true);
        }
      }
    } catch (e) {
      _regionalError = 'Unable to load regional predictions: $e';
    } finally {
      _isLoadingRegional = false;
      notifyListeners();
    }
  }

  Future<void> addMonitoredLocation({
    required String name,
    required String district,
    required String state,
    required double latitude,
    required double longitude,
    bool isFavorite = false,
  }) async {
    await apiService.addSavedLocation(
      name: name,
      district: district,
      state: state,
      latitude: latitude,
      longitude: longitude,
      isFavorite: isFavorite,
    );
    await loadSavedAndRegionalPredictions();
  }

  Future<void> toggleFavoriteLocation(int savedId, bool currentFavorite) async {
    await apiService.toggleSavedFavorite(savedId, !currentFavorite);
    await loadSavedAndRegionalPredictions();
  }

  Future<void> removeMonitoredLocation(int savedId) async {
    await apiService.deleteSavedLocation(savedId);
    await loadSavedAndRegionalPredictions();
  }

  Future<void> loadOfficialAdvisories({String? state, String? district}) async {
    try {
      final data = await apiService.fetchOfficialAdvisories(
        state: state,
        district: district,
      );
      _officialAdvisoriesAvailable = data['available'] == true;
      _officialAdvisoriesError = data['error']?.toString();
      _officialAdvisories = ((data['advisories'] as List<dynamic>?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(OfficialAdvisoryModel.fromJson)
          .toList();
      notifyListeners();
    } catch (e) {
      _officialAdvisoriesAvailable = false;
      _officialAdvisoriesError = 'Official advisories feed unavailable.';
      _officialAdvisories = [];
      notifyListeners();
    }
  }
}
