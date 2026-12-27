import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants/app_colors.dart';
import '../models/ml_flood_prediction_model.dart';
import '../providers/ml_prediction_provider.dart';

class MlPredictionCard extends StatefulWidget {
  final MlPredictionProvider provider;
  final VoidCallback? onOpenMap;

  const MlPredictionCard({super.key, required this.provider, this.onOpenMap});

  @override
  State<MlPredictionCard> createState() => _MlPredictionCardState();
}

class _MlPredictionCardState extends State<MlPredictionCard> {
  final TextEditingController _searchController = TextEditingController();

  Future<void> _openOfficialCwcForecast() async {
    final uri = Uri.parse('https://aff.india-water.gov.in/table.php');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _categoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'severe':
        return const Color(0xFFDC2626);
      case 'high':
        return const Color(0xFFEA580C);
      case 'moderate':
        return const Color(0xFFD97706);
      case 'low':
        return const Color(0xFF16A34A);
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final pred = provider.prediction;
    final accent = pred != null
        ? _categoryColor(pred.riskCategory)
        : AppColors.primary;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: pred != null ? accent.withAlpha(110) : Colors.grey.shade200,
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header + Model Estimate Badge + Refresh
          Row(
            children: [
              Icon(Icons.water_damage_rounded, color: accent, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '24H ML FLOOD PREDICTION',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withAlpha(120),
                  ),
                ),
                child: const Text(
                  'MODEL ESTIMATE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Refresh Prediction',
                onPressed: provider.isLoading
                    ? null
                    : () => provider.refreshPrediction(),
                icon: const Icon(Icons.refresh_rounded, size: 20),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),

          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _openOfficialCwcForecast,
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: const Text('Official CWC 7-day station forecast'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // My Location vs Explore Regions Mode Switcher
          SegmentedButton<MonitoringMode>(
            segments: const [
              ButtonSegment<MonitoringMode>(
                value: MonitoringMode.myLocation,
                icon: Icon(Icons.my_location_rounded, size: 16),
                label: Text('My Location'),
              ),
              ButtonSegment<MonitoringMode>(
                value: MonitoringMode.exploreRegions,
                icon: Icon(Icons.travel_explore_rounded, size: 16),
                label: Text('Explore Regions'),
              ),
            ],
            selected: {provider.mode},
            onSelectionChanged: (sel) {
              final next = sel.first;
              provider.setMode(next);
              if (next == MonitoringMode.myLocation &&
                  provider.myLocationPrediction == null &&
                  !provider.isLoading) {
                provider.detectGpsAndPredict(switchToMyLocation: true);
              }
            },
          ),

          if (!provider.isMyLocationMode) ...[
            const SizedBox(height: 12),
            _buildExploreSearchBar(context, provider),
          ],

          if (provider.isMyLocationMode && provider.gpsStatusNote != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: provider.isUsingFallbackLocation
                    ? const Color(0xFFFFFBEB)
                    : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: provider.isUsingFallbackLocation
                      ? const Color(0xFFFCD34D)
                      : const Color(0xFF93C5FD),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    provider.isUsingFallbackLocation
                        ? Icons.location_searching_rounded
                        : Icons.gps_fixed_rounded,
                    size: 15,
                    color: provider.isUsingFallbackLocation
                        ? const Color(0xFFB45309)
                        : AppColors.primary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      provider.gpsStatusNote!,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: provider.isUsingFallbackLocation
                            ? const Color(0xFF92400E)
                            : AppColors.primaryDark,
                      ),
                    ),
                  ),
                  if (provider.isUsingFallbackLocation)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!kIsWeb && provider.permissionDenied)
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () =>
                                provider.openLocationOrAppSettings(),
                            child: const Text(
                              'Settings',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => provider.detectGpsAndPredict(),
                          child: const Text(
                            'Retry GPS',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          if (provider.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Checking location & live flood risk...',
                      style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
                    ),
                  ),
                ],
              ),
            )
          else if (provider.errorMessage != null || pred == null)
            _buildUnavailableState(context, provider)
          else
            _buildPredictionContent(context, provider, pred, accent),
        ],
      ),
    );
  }

  Widget _buildExploreSearchBar(
    BuildContext context,
    MlPredictionProvider provider,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText:
                      'Search Indian city, district, or state (e.g. Guwahati)',
                  hintStyle: const TextStyle(fontSize: 12.5),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            provider.clearSearch();
                            setState(() {});
                          },
                        )
                      : null,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onChanged: (val) {
                  setState(() {});
                  provider.searchIndianLocations(val);
                },
                onSubmitted: (val) => provider.searchIndianLocations(val),
              ),
            ),
            if (widget.onOpenMap != null) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: widget.onOpenMap,
                icon: const Icon(Icons.map_rounded, size: 16),
                label: const Text('Map'),
              ),
            ],
          ],
        ),
        if (provider.isSearching)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (provider.searchError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              provider.searchError!,
              style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
            ),
          )
        else if (provider.hasSearched &&
            !provider.isSearching &&
            provider.searchResults.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'No matching Indian locations found. Try a state, district, or city (e.g. Assam, Guwahati, Kochi).',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ),
        if (provider.searchResults.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            constraints: const BoxConstraints(maxHeight: 180),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: provider.searchResults.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = provider.searchResults[index];
                return ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    item.displayName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${item.latitude.toStringAsFixed(3)}, ${item.longitude.toStringAsFixed(3)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onTap: () {
                    _searchController.text = item.displayName;
                    provider.clearSearch();
                    provider.exploreLocation(
                      latitude: item.latitude,
                      longitude: item.longitude,
                      name: item.name,
                      state: item.state,
                      district: item.district,
                    );
                  },
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildUnavailableState(
    BuildContext context,
    MlPredictionProvider provider,
  ) {
    final isEmptyExplore =
        !provider.isMyLocationMode &&
        provider.lastLatitude == null &&
        provider.errorMessage == null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isEmptyExplore
            ? const Color(0xFFF1F5F9)
            : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isEmptyExplore
              ? const Color(0xFFCBD5E1)
              : const Color(0xFFFCA5A5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isEmptyExplore
                    ? Icons.travel_explore_rounded
                    : Icons.warning_amber_rounded,
                color: isEmptyExplore
                    ? AppColors.primary
                    : const Color(0xFFDC2626),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isEmptyExplore
                      ? 'Select an Indian Region to Explore'
                      : provider.permissionDenied
                      ? 'GPS Permission Denied'
                      : 'Prediction Unavailable',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: isEmptyExplore
                        ? AppColors.textPrimary
                        : const Color(0xFF991B1B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isEmptyExplore
                ? 'Search any Indian city, district, or state above, or pick a region on the Hazard Map.'
                : (provider.errorMessage ??
                      'Live environmental data is unavailable. No flood prediction can be shown.'),
            style: TextStyle(
              fontSize: 12.5,
              color: isEmptyExplore
                  ? AppColors.textSecondary
                  : const Color(0xFF7F1D1D),
            ),
          ),
          if (provider.missingFields.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Missing fields: ${provider.missingFields.join(', ')}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF991B1B),
              ),
            ),
          ],
          if (!isEmptyExplore) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (provider.isMyLocationMode)
                  OutlinedButton.icon(
                    onPressed: () => provider.detectGpsAndPredict(),
                    icon: const Icon(Icons.my_location_rounded, size: 16),
                    label: const Text('Retry GPS'),
                  ),
                if (provider.isMyLocationMode &&
                    provider.permissionDenied &&
                    !kIsWeb)
                  OutlinedButton.icon(
                    onPressed: () => provider.openLocationOrAppSettings(),
                    icon: const Icon(Icons.settings_rounded, size: 16),
                    label: const Text('Open Settings'),
                  ),
                ElevatedButton.icon(
                  onPressed: () =>
                      provider.setMode(MonitoringMode.exploreRegions),
                  icon: const Icon(Icons.search_rounded, size: 16),
                  label: const Text('Explore Regions'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPredictionContent(
    BuildContext context,
    MlPredictionProvider provider,
    MlFloodPredictionModel pred,
    Color accent,
  ) {
    final f = pred.featuresUsed;
    String inputValue(String key, String Function(double) format) {
      final value = f[key];
      if (pred.imputedFields.contains(key) || value == null) {
        return 'Model median';
      }
      return format(value);
    }
    final progress = (pred.floodRiskScore / 100.0).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pred.isHighOrSevere) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFEF4444)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_active_rounded,
                  color: Color(0xFFDC2626),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'UNOFFICIAL MODEL ESTIMATE: ${pred.riskCategory.toUpperCase()} 24h risk for ${pred.locationName} (${pred.floodRiskScore.toStringAsFixed(1)}/100). Follow official notices.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF991B1B),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Location & Coordinates
        Row(
          children: [
            const Icon(Icons.place_rounded, size: 16, color: AppColors.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${pred.locationName} (${pred.latitude.toStringAsFixed(4)}, ${pred.longitude.toStringAsFixed(4)})',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                await provider.addMonitoredLocation(
                  name: pred.city.isNotEmpty ? pred.city : pred.locationName,
                  district: pred.district,
                  state: pred.state,
                  latitude: pred.latitude,
                  longitude: pred.longitude,
                  isFavorite: true,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Added ${pred.locationName} to Monitored Regions.',
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.bookmark_add_outlined, size: 16),
              label: const Text('Monitor', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        if (pred.district.isNotEmpty || pred.state.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 22, bottom: 8),
            child: Text(
              [
                if (pred.district.isNotEmpty) pred.district,
                if (pred.state.isNotEmpty) pred.state,
              ].join(', '),
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${pred.riskCategory.toUpperCase()} RISK',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            Text(
              'Score: ${pred.floodRiskScore.toStringAsFixed(1)}/100',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: const Color(0xFFE2E8F0),
            valueColor: AlwaysStoppedAnimation<Color>(accent),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Forecast: ${pred.forecastHorizon}  •  Observed: ${pred.observationDate}',
          style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
        ),
        const SizedBox(height: 2),
        Text(
          'Timestamp: ${pred.predictionTimestamp}',
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 10),

        // Training Coverage Indicator
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: pred.withinTrainingCoverage
                ? const Color(0xFFF0FDF4)
                : const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: pred.withinTrainingCoverage
                  ? const Color(0xFFBBF7D0)
                  : const Color(0xFFFDE68A),
            ),
          ),
          child: Text(
            pred.coverageNote.isNotEmpty
                ? pred.coverageNote
                : (pred.withinTrainingCoverage
                      ? 'Within 44-district training coverage.'
                      : 'Outside 44-district training coverage; this is an unvalidated extrapolation.'),
            style: TextStyle(
              fontSize: 11.5,
              color: pred.withinTrainingCoverage
                  ? const Color(0xFF166534)
                  : const Color(0xFF92400E),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Live Environmental Data
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _envChip(
              'Rain Today',
              inputValue('precipitation_sum', (v) => '${v.toStringAsFixed(1)} mm'),
            ),
            _envChip(
              '7-Day Rain',
              inputValue('precip_7d_sum', (v) => '${v.toStringAsFixed(1)} mm'),
            ),
            _envChip(
              'Temp',
              inputValue('temperature_2m_mean', (v) => '${v.toStringAsFixed(1)} °C'),
            ),
            _envChip(
              'Humidity',
              inputValue('relative_humidity_2m_mean', (v) => '${v.toStringAsFixed(0)}%'),
            ),
            _envChip(
              'Soil Moisture',
              inputValue('soil_moisture_0_to_7cm_mean', (v) => '${v.toStringAsFixed(3)} m³/m³'),
            ),
            _envChip(
              'River Discharge',
              inputValue('river_discharge', (v) => '${v.toStringAsFixed(2)} m³/s'),
            ),
          ],
        ),
        if (pred.imputedFields.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Some provider data was unavailable. “Model median” uses the trained model’s learned baseline for those inputs.',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
          ),
        ],

        // Official Advisories (kept strictly separate from ML estimate)
        if (pred.officialAdvisories.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF93C5FD)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'OFFICIAL GOVERNMENT ADVISORY (SEPARATE FROM ML)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E40AF),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${pred.officialAdvisories.first.title} — ${pred.officialAdvisories.first.area}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
                Text(
                  'Source: ${pred.officialAdvisories.first.source} • ${pred.officialAdvisories.first.effectiveStartTime ?? ''}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF3B82F6),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),
        const Divider(height: 1),
        const SizedBox(height: 8),
        const Text(
          'Unofficial model estimate only. This is not a government flood warning.',
          style: TextStyle(
            fontSize: 11,
            color: Color(0xFF64748B),
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _envChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}
