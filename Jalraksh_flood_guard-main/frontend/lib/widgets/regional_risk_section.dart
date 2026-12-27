import 'package:flutter/material.dart';
import '../core/constants/app_colors.dart';
import '../models/ml_flood_prediction_model.dart';
import '../providers/ml_prediction_provider.dart';

class RegionalRiskSection extends StatefulWidget {
  final MlPredictionProvider provider;
  final VoidCallback? onOpenMap;

  const RegionalRiskSection({
    super.key,
    required this.provider,
    this.onOpenMap,
  });

  @override
  State<RegionalRiskSection> createState() => _RegionalRiskSectionState();
}

class _RegionalRiskSectionState extends State<RegionalRiskSection> {
  String _selectedState = 'Karnataka';

  Color _riskColor(String category) {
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
    final states = provider.availableStates.isNotEmpty
        ? provider.availableStates
        : [
            'Assam',
            'Bihar',
            'Kerala',
            'Maharashtra',
            'West Bengal',
            'Odisha',
            'Uttar Pradesh',
            'Andhra Pradesh',
            'Karnataka',
            'Arunachal Pradesh', 'Chhattisgarh', 'Goa', 'Gujarat', 'Haryana',
            'Himachal Pradesh', 'Jharkhand', 'Madhya Pradesh', 'Manipur',
            'Meghalaya', 'Mizoram', 'Nagaland', 'Punjab', 'Rajasthan', 'Sikkim',
            'Tamil Nadu', 'Telangana', 'Tripura', 'Uttarakhand', 'Andaman and Nicobar Islands',
            'Chandigarh', 'Dadra and Nagar Haveli and Daman and Diu', 'Delhi',
            'Jammu and Kashmir', 'Ladakh', 'Lakshadweep', 'Puducherry',
          ];
    if (provider.selectedRegionState != null &&
        states.contains(provider.selectedRegionState)) {
      _selectedState = provider.selectedRegionState!;
    } else if (!states.contains(_selectedState) && states.isNotEmpty) {
      _selectedState = states.first;
    }

    final stateDistricts = provider.regionCatalog
        .where((r) => (r['state'] ?? '').toString() == _selectedState)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // -----------------------------------------------------------------
        // 5. Flood-Prone Regions (9 States -> Specific District/City)
        // -----------------------------------------------------------------
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'FLOOD-PRONE REGIONS (INDIA)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Select a state and district/city to inspect its own coordinates and live flood risk.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: states.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final st = states[idx];
                      final selected = st == _selectedState;
                      return ChoiceChip(
                        label: Text(st, style: const TextStyle(fontSize: 12)),
                        selected: selected,
                        onSelected: (_) {
                          setState(() => _selectedState = st);
                          provider.selectRegionState(st);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                if (stateDistricts.isEmpty)
                  Text(
                    provider.regionCatalog.isEmpty
                        ? 'Loading district points...'
                        : 'No district marker is listed for $_selectedState yet.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: stateDistricts.map((loc) {
                      final name = (loc['name'] ?? '').toString();
                      final district = (loc['district'] ?? name).toString();
                      final state = (loc['state'] ?? '').toString();
                      final lat = (loc['latitude'] as num).toDouble();
                      final lon = (loc['longitude'] as num).toDouble();

                      return ActionChip(
                        avatar: const Icon(Icons.location_on_outlined, size: 16),
                        label: Text('$name ($district)', style: const TextStyle(fontSize: 12)),
                        onPressed: () {
                          provider.exploreLocation(
                            latitude: lat,
                            longitude: lon,
                            name: name,
                            state: state,
                            district: district,
                          );
                        },
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // -----------------------------------------------------------------
        // 6. Regional Risk Dashboard (Monitored & Saved Locations)
        // -----------------------------------------------------------------
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'REGIONAL MODEL ESTIMATES',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: provider.sortByRiskDescending
                          ? 'Sorted by Risk (High -> Low)'
                          : 'Sorted by Favorites & Name',
                      onPressed: () => provider.toggleSortOrder(),
                      icon: Icon(
                        provider.sortByRiskDescending
                            ? Icons.sort_rounded
                            : Icons.star_rounded,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: 'Refresh All Monitored Regions',
                      onPressed: provider.isLoadingRegional
                          ? null
                          : () => provider.loadSavedAndRegionalPredictions(),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: 'Add Monitored Location',
                      onPressed: () => _showAddLocationDialog(context, provider),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  provider.sortByRiskDescending
                      ? 'Sorted by model estimate (highest first)'
                      : 'Sorted by favorites & name',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 12),
                if (provider.isLoadingRegional)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
                  )
                else if (provider.regionalError != null)
                  Text(
                    provider.regionalError!,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFFDC2626)),
                  )
                else if (provider.regionalPredictions.isEmpty)
                  const Text(
                    'No monitored locations yet. Tap + to add an Indian city or district.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: provider.regionalPredictions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final item = provider.regionalPredictions[idx];
                      return _buildRegionalItemCard(context, provider, item);
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRegionalItemCard(
    BuildContext context,
    MlPredictionProvider provider,
    MlFloodPredictionModel item,
  ) {
    final color = item.dataAvailable ? _riskColor(item.riskCategory) : const Color(0xFF94A3B8);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        provider.exploreLocation(
          latitude: item.latitude,
          longitude: item.longitude,
          name: item.locationName,
          state: item.state,
          district: item.district,
        );
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withAlpha(90)),
        ),
        child: Row(
          children: [
            if (item.savedId != null)
              IconButton(
                tooltip: item.isFavorite ? 'Remove favorite' : 'Mark favorite',
                icon: Icon(
                  item.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: item.isFavorite ? const Color(0xFFF59E0B) : const Color(0xFF94A3B8),
                  size: 20,
                ),
                onPressed: () => provider.toggleFavoriteLocation(item.savedId!, item.isFavorite),
                visualDensity: VisualDensity.compact,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.locationName,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    [
                      if (item.district.isNotEmpty) item.district,
                      if (item.state.isNotEmpty) item.state,
                    ].join(', '),
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                  ),
                  if (!item.dataAvailable)
                    Text(
                      item.error ?? 'Environmental data unavailable',
                      style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626)),
                    )
                  else
                    Text(
                      'Rain: ${(item.featuresUsed['precipitation_sum'] ?? 0).toStringAsFixed(1)}mm • 7d: ${(item.featuresUsed['precip_7d_sum'] ?? 0).toStringAsFixed(1)}mm • River: ${(item.featuresUsed['river_discharge'] ?? 0).toStringAsFixed(1)} m³/s',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withAlpha(25),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    item.dataAvailable
                        ? '${item.riskCategory} (${item.floodRiskScore.toStringAsFixed(0)})'
                        : 'Unavailable',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                if (item.savedId != null)
                  IconButton(
                    tooltip: 'Remove location',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFF94A3B8)),
                    onPressed: () => provider.removeMonitoredLocation(item.savedId!),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showAddLocationDialog(
    BuildContext context,
    MlPredictionProvider provider,
  ) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Add Monitored Location'),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: ctrl,
                      decoration: const InputDecoration(
                        hintText: 'Search Indian city or district...',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                      onChanged: (v) async {
                        await provider.searchIndianLocations(v);
                        setDialogState(() {});
                      },
                    ),
                    const SizedBox(height: 10),
                    if (provider.isSearching) const LinearProgressIndicator(),
                    SizedBox(
                      height: 200,
                      child: ListView.builder(
                        itemCount: provider.searchResults.length,
                        itemBuilder: (_, i) {
                          final item = provider.searchResults[i];
                          return ListTile(
                            dense: true,
                            title: Text(item.displayName),
                            onTap: () async {
                              Navigator.pop(ctx);
                              provider.clearSearch();
                              await provider.addMonitoredLocation(
                                name: item.name,
                                district: item.district,
                                state: item.state,
                                latitude: item.latitude,
                                longitude: item.longitude,
                                isFavorite: false,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    provider.clearSearch();
                    Navigator.pop(ctx);
                  },
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
