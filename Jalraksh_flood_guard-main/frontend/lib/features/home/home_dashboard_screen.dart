import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../providers/app_state_provider.dart';
import '../../providers/ml_prediction_provider.dart';
import '../../widgets/ml_prediction_card.dart';
import '../../widgets/regional_risk_section.dart';
import '../../widgets/status_banner.dart';

class HomeDashboardScreen extends StatefulWidget {
  final Function(int) onNavigateToTab;

  const HomeDashboardScreen({
    super.key,
    required this.onNavigateToTab,
  });

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen>
    with WidgetsBindingObserver {
  String? _lastWarnedTimestamp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMlPrediction();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final mlProv = Provider.of<MlPredictionProvider>(context, listen: false);
      if (mlProv.permissionDenied || mlProv.isUsingFallbackLocation) {
        mlProv.detectGpsAndPredict(switchToMyLocation: false);
      }
    }
  }

  Future<void> _loadMlPrediction() async {
    final mlProv = Provider.of<MlPredictionProvider>(context, listen: false);
    // Start GPS detection immediately without waiting for other backend requests.
    mlProv.detectGpsAndPredict().then((_) => _maybeShowHighRiskWarning(mlProv));
    await Future.wait([
      mlProv.loadFloodProneRegionsCatalog(),
      mlProv.loadSavedAndRegionalPredictions(),
      mlProv.loadOfficialAdvisories(),
    ]);
  }

  void _maybeShowHighRiskWarning(MlPredictionProvider mlProv) {
    final pred = mlProv.prediction;
    if (!mounted || pred == null || !pred.dataAvailable || !pred.isHighOrSevere) {
      return;
    }
    if (_lastWarnedTimestamp == pred.predictionTimestamp) return;
    _lastWarnedTimestamp = pred.predictionTimestamp;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFFDC2626),
        duration: const Duration(seconds: 6),
        content: Text(
          'High Flood Risk Warning (${pred.riskCategory} - ${pred.floodRiskScore.toStringAsFixed(1)}/100) [Experimental Estimate]',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _loadData({bool force = false}) async {
    await _loadMlPrediction();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final mlProv = context.watch<MlPredictionProvider>();

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: _buildAppBar(context, appState, mlProv),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await Future.wait([
            mlProv.refreshPrediction(),
            mlProv.loadFloodProneRegionsCatalog(),
            mlProv.loadSavedAndRegionalPredictions(),
            mlProv.loadOfficialAdvisories(),
          ]);
          _maybeShowHighRiskWarning(mlProv);
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            // Show offline notice only when offline
            if (appState.isOffline)
              StatusBanner.offlineNotice(
                onRetry: () {
                  appState.toggleOfflineMode();
                  _loadData(force: true);
                },
              ),

            const SizedBox(height: 12),

            // 1. My Location ML Flood Prediction (first)
            MlPredictionCard(
              provider: mlProv,
              onOpenMap: () => widget.onNavigateToTab(2),
            ),

            const SizedBox(height: 18),

            // 2. Other States Flood Risk (Flood-Prone Regions & Regional Dashboard)
            RegionalRiskSection(
              provider: mlProv,
              onOpenMap: () => widget.onNavigateToTab(2),
            ),

            const SizedBox(height: 18),

            // 3. Quick Action Grid
            _buildQuickActionsGrid(context),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
      BuildContext context, AppStateProvider appState, MlPredictionProvider mlProv) {
    final activePred = mlProv.prediction;
    final hasGps = mlProv.gpsLatitude != null && mlProv.gpsLongitude != null;
    final locationSubtitle = activePred != null
        ? '${mlProv.isMyLocationMode ? "My Location" : "Explore"}: ${activePred.locationName}'
        : (mlProv.isMyLocationMode
            ? (hasGps
                ? 'GPS: ${mlProv.gpsLatitude!.toStringAsFixed(3)}, ${mlProv.gpsLongitude!.toStringAsFixed(3)}'
                : (mlProv.permissionDenied ? 'Enable Location Access' : 'Detecting GPS...'))
            : 'Explore Regions');
    return AppBar(
      elevation: 0,
      backgroundColor: Colors.white,
      titleSpacing: 16,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppColors.primary.withAlpha(20),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.shield_rounded,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                AppConstants.appName,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
              InkWell(
                onTap: () => _showLocationSelectorDialog(context, appState),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      size: 13,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        locationSubtitle,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: AppColors.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        // Offline / Live Toggle simulation chip
        IconButton(
          tooltip: 'Toggle Offline / Online Simulation',
          icon: Icon(
            appState.isOffline
                ? Icons.wifi_off_rounded
                : Icons.wifi_rounded,
            color: appState.isOffline ? AppColors.error : AppColors.success,
            size: 22,
          ),
          onPressed: () {
            appState.toggleOfflineMode();
            if (!appState.isOffline) {
              _loadData(force: true);
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  appState.isOffline
                      ? 'Switched to Offline Mode (Cached Telemetry)'
                      : 'Switched to Online Mode — Refreshing live telemetry...',
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          },
        ),
        // Alert Bell with Badge (live experimental + official alerts count)
        Consumer<MlPredictionProvider>(
          builder: (context, ml, _) {
            final alertCount =
                ml.experimentalNotifications.length + ml.officialAdvisories.length;
            return Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.notifications_outlined),
                  onPressed: () {
                    widget.onNavigateToTab(3); // Go to Alerts tab
                  },
                ),
                if (alertCount > 0)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.riskSevere,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$alertCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _buildQuickActionsGrid(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'EMERGENCY & PREPAREDNESS MODULES',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              _buildQuickActionTile(
                title: 'Hazard Map',
                subtitle: 'World Google Map',
                icon: Icons.map_rounded,
                color: const Color(0xFF0288D1),
                onTap: () => widget.onNavigateToTab(2), // Hazard Map
              ),
              _buildQuickActionTile(
                title: 'Flood Risk',
                subtitle: 'CWC Telemetry',
                icon: Icons.tsunami_rounded,
                color: const Color(0xFF1976D2),
                onTap: () => widget.onNavigateToTab(4), // Flood Risk
              ),
              _buildQuickActionTile(
                title: 'Active Alerts',
                subtitle: 'NDMA Warns',
                icon: Icons.notifications_active_rounded,
                color: const Color(0xFFD32F2F),
                onTap: () => widget.onNavigateToTab(3), // Alerts
              ),
              _buildQuickActionTile(
                title: 'Multi-Disaster',
                subtitle: '9 Hazard Monitor',
                icon: Icons.warning_rounded,
                color: const Color(0xFFF57C00),
                onTap: () => widget.onNavigateToTab(5), // Disasters
              ),
              _buildQuickActionTile(
                title: 'Safety Guide',
                subtitle: 'Prep Checklist',
                icon: Icons.fact_check_rounded,
                color: const Color(0xFF388E3C),
                onTap: () => widget.onNavigateToTab(6), // Safety
              ),
              _buildQuickActionTile(
                title: 'Emergency',
                subtitle: 'Quick Call 112',
                icon: Icons.emergency_rounded,
                color: const Color(0xFFC2185B),
                onTap: () => widget.onNavigateToTab(7), // Emergency Contacts
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withAlpha(25),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  }

  void _showLocationSelectorDialog(
      BuildContext context, AppStateProvider appState) {
    final mlProvider = Provider.of<MlPredictionProvider>(context, listen: false);
    final searchController = TextEditingController();
    Timer? searchDebounce;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final ml = ctx.watch<MlPredictionProvider>();
            final query = searchController.text.trim();
            final showingSearch = query.length >= 2;
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.82,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 10, 12),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Choose your area', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                                SizedBox(height: 3),
                                Text('Search states, districts, towns or villages across India', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                              ],
                            ),
                          ),
                          IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: searchController,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Type a state, district or village',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: query.isEmpty ? null : IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              searchController.clear();
                              mlProvider.clearSearch();
                              setSheetState(() {});
                            },
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF4F7FB),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                        onChanged: (value) {
                          searchDebounce?.cancel();
                          setSheetState(() {});
                          if (value.trim().length < 2) {
                            mlProvider.clearSearch();
                            return;
                          }
                          searchDebounce = Timer(const Duration(milliseconds: 350), () {
                            mlProvider.searchIndianLocations(value);
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: showingSearch
                          ? _buildLocationSearchResults(ctx, ml, mlProvider)
                          : ListView.builder(
                              itemCount: appState.allLocations.length,
                              itemBuilder: (ctx, i) {
                                final loc = appState.allLocations[i];
                                final selected = loc['id'] == appState.selectedLocationId;
                                return ListTile(
                                  leading: Icon(selected ? Icons.check_circle_rounded : Icons.location_city_rounded, color: selected ? AppColors.primary : AppColors.textSecondary),
                                  title: Text(loc['name'], style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? AppColors.primary : AppColors.textPrimary)),
                                  subtitle: Text('${loc['state']} • ${loc['basin']}', style: const TextStyle(fontSize: 12)),
                                  trailing: loc['highRisk'] == true ? const Icon(Icons.water_rounded, color: AppColors.riskSevere, size: 18) : null,
                                  onTap: () {
                                    appState.changeLocation(loc['id'] as String);
                                    mlProvider.exploreLocation(
                                      latitude: (loc['latitude'] as num).toDouble(),
                                      longitude: (loc['longitude'] as num).toDouble(),
                                      name: loc['name'] as String,
                                      state: loc['state'] as String,
                                    );
                                    Navigator.pop(ctx);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      searchDebounce?.cancel();
      searchController.dispose();
      mlProvider.clearSearch();
    });
  }

  Widget _buildLocationSearchResults(
    BuildContext context,
    MlPredictionProvider ml,
    MlPredictionProvider provider,
  ) {
    if (ml.isSearching) {
      return const Center(child: CircularProgressIndicator());
    }
    if (ml.searchError != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(ml.searchError!, textAlign: TextAlign.center)));
    }
    if (!ml.hasSearched) {
      return const Center(child: Text('Searching locations in India…'));
    }
    if (ml.searchResults.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No matching places found. Try a nearby town or district name.', textAlign: TextAlign.center)));
    }
    return ListView.builder(
      itemCount: ml.searchResults.length,
      itemBuilder: (ctx, index) {
        final place = ml.searchResults[index];
        return ListTile(
          leading: const CircleAvatar(backgroundColor: Color(0xFFE7F2FF), child: Icon(Icons.place_rounded, color: AppColors.primary)),
          title: Text(place.name, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          subtitle: Text([place.district, place.state].where((value) => value.isNotEmpty).join(' • ')),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
          onTap: () {
            provider.exploreLocation(
              latitude: place.latitude,
              longitude: place.longitude,
              name: place.name,
              state: place.state,
              district: place.district,
            );
            Navigator.pop(ctx);
          },
        );
      },
    );
  }

