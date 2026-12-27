import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants/app_colors.dart';
import '../providers/ml_prediction_provider.dart';

class CwcForecastCard extends StatefulWidget {
  final MlPredictionProvider provider;

  const CwcForecastCard({super.key, required this.provider});

  @override
  State<CwcForecastCard> createState() => _CwcForecastCardState();
}

class _CwcForecastCardState extends State<CwcForecastCard> {
  Future<Map<String, dynamic>>? _request;
  double? _lastLat;
  double? _lastLon;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant CwcForecastCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lat = widget.provider.lastLatitude;
    final lon = widget.provider.lastLongitude;
    if (lat != _lastLat || lon != _lastLon) _refresh();
  }

  void _refresh() {
    _lastLat = widget.provider.lastLatitude;
    _lastLon = widget.provider.lastLongitude;
    if (_lastLat == null || _lastLon == null) {
      setState(() => _request = null);
      return;
    }
    setState(() {
      _request = widget.provider.apiService.fetchCwcForecasts(
        latitude: _lastLat,
        longitude: _lastLon,
      );
    });
  }

  Color _riskColor(String category) {
    switch (category.toLowerCase()) {
      case 'extreme':
        return const Color(0xFFB91C1C);
      case 'severe':
        return const Color(0xFFDC2626);
      case 'above normal':
        return const Color(0xFFD97706);
      case 'normal':
        return const Color(0xFF15803D);
      default:
        return AppColors.textSecondary;
    }
  }

  Future<void> _openCwc() async {
    await launchUrl(
      Uri.parse('https://aff.india-water.gov.in/table.php'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: [
          BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.water_damage_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'CWC OFFICIAL FLOOD FORECAST',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .5, color: Color(0xFF334155)),
                ),
              ),
              IconButton(
                tooltip: 'Refresh CWC forecast',
                visualDensity: VisualDensity.compact,
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          const Text(
            'Station forecast categories and water levels are retrieved from CWC. No GPS-level risk is inferred when there is no matching station.',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35),
          ),
          const SizedBox(height: 10),
          if (_request == null)
            const Text('Waiting for a selected GPS or explored location.', style: TextStyle(color: Color(0xFF64748B), fontSize: 13))
          else
            FutureBuilder<Map<String, dynamic>>(
              future: _request,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Row(children: [SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Retrieving CWC station forecast…')]),
                  );
                }
                if (snapshot.hasError) {
                  return Text('CWC forecast unavailable: ${snapshot.error}', style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12.5));
                }
                final data = snapshot.data ?? const <String, dynamic>{};
                final stations = (data['stations'] as List<dynamic>? ?? const [])
                    .whereType<Map<String, dynamic>>()
                    .toList();
                if (stations.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No CWC forecast station matched this location’s district. No risk category is shown.', style: TextStyle(color: Color(0xFF7F1D1D), fontSize: 12.5)),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (data['model_run_time'] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('CWC model run: ${data['model_run_time']}', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                      ),
                    ...stations.take(5).map((station) {
                      final category = (station['risk_category'] ?? 'Unavailable').toString();
                      final shortRange = (station['short_range'] as Map<String, dynamic>?) ?? const {};
                      final level = (shortRange['water_level_m'] ?? '').toString();
                      final days = (station['forecast_days'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().toList();
                      final firstDay = days.isNotEmpty ? days.first : const <String, dynamic>{};
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(11), border: Border.all(color: const Color(0xFFE2E8F0))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text('${station['station'] ?? 'CWC station'} · ${station['river'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                                Text('PEAK ${category.toUpperCase()}', style: TextStyle(color: _riskColor(category), fontWeight: FontWeight.w800, fontSize: 11)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('${station['district'] ?? ''}, ${station['state'] ?? ''} · Current ${station['current_condition'] ?? 'not reported'} · Short-range level ${level.isEmpty ? 'not reported' : '$level m'}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
                            if (station['peak_forecast'] is Map<String, dynamic>)
                              Builder(builder: (context) {
                                final peak = station['peak_forecast'] as Map<String, dynamic>;
                                final day = peak['day'];
                                return Text('Peak CWC category: ${peak['condition'] ?? 'Unavailable'}${day == null ? '' : day == 0 ? ' (short-range)' : ' (Day $day)'} · ${peak['time'] ?? ''}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)));
                              }),
                            if (firstDay.isNotEmpty)
                              Text('Day 1: ${firstDay['condition'] ?? 'not reported'} · ${firstDay['max_water_level_m'] ?? 'level not reported'} m · ${firstDay['time'] ?? ''}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
                          ],
                        ),
                      );
                    }),
                    if (stations.length > 5)
                      Text('+ ${stations.length - 5} more matching CWC stations', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                  ],
                );
              },
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _openCwc,
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: const Text('Open CWC forecast table'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 2)),
            ),
          ),
        ],
      ),
    );
  }
}
