import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../models/ml_flood_prediction_model.dart';
import '../../providers/ml_prediction_provider.dart';

class FloodRiskScreen extends StatelessWidget {
  const FloodRiskScreen({super.key});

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
    final mlProv = context.watch<MlPredictionProvider>();
    final pred = mlProv.prediction;

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '24-Hour Flood Risk Analysis',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            Text(
              pred != null
                  ? '${mlProv.isMyLocationMode ? "My Location" : "Explore"}: ${pred.locationName}'
                  : 'No active location selected',
              style: const TextStyle(fontSize: 12, color: AppColors.secondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Prediction',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: mlProv.isLoading ? null : () => mlProv.refreshPrediction(),
          ),
        ],
      ),
      body: mlProv.isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => mlProv.refreshPrediction(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (pred == null || !pred.dataAvailable)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Text(
                        mlProv.errorMessage ??
                            'Live environmental data is unavailable for the selected location.',
                        style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
                      ),
                    )
                  else ...[
                    _buildSummaryCard(pred),
                    const SizedBox(height: 16),
                    _buildEnvironmentalCard(pred),
                    const SizedBox(height: 16),
                    _buildCoverageAndDisclaimerCard(pred),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildSummaryCard(MlFloodPredictionModel pred) {
    final color = _riskColor(pred.riskCategory);
    final progress = (pred.floodRiskScore / 100.0).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withAlpha(120), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  pred.locationName,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'EXPERIMENTAL',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Coordinates: ${pred.latitude.toStringAsFixed(4)}, ${pred.longitude.toStringAsFixed(4)} • Horizon: ${pred.forecastHorizon}',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${pred.riskCategory.toUpperCase()} RISK',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color),
              ),
              Text(
                '${pred.floodRiskScore.toStringAsFixed(1)} / 100',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Observation date: ${pred.observationDate} • Predicted at: ${pred.predictionTimestamp}',
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildEnvironmentalCard(MlFloodPredictionModel pred) {
    final f = pred.featuresUsed;

    String displayFeature(String key, int digits, String unit) {
      final value = f[key];
      if (value == null || pred.imputedFields.contains(key)) {
        return 'Model median*';
      }
      return '${value.toStringAsFixed(digits)} $unit';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LIVE ENVIRONMENTAL INPUTS',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 12),
          _metricRow('Precipitation Today', displayFeature('precipitation_sum', 2, 'mm')),
          _metricRow('Previous 7-Day Rainfall', displayFeature('precip_7d_sum', 2, 'mm')),
          _metricRow('Mean Temperature', displayFeature('temperature_2m_mean', 1, '°C')),
          _metricRow('Relative Humidity', displayFeature('relative_humidity_2m_mean', 0, '%')),
          _metricRow('Soil Moisture (0–7 cm)', displayFeature('soil_moisture_0_to_7cm_mean', 4, 'm³/m³')),
          _metricRow('River Discharge (GloFAS)', displayFeature('river_discharge', 2, 'm³/s')),
          if (pred.imputedFields.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '*${pred.imputedFields.join(', ')} were unavailable from live feeds and used the model’s training median; they are not live measurements.',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF92400E), height: 1.35),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
          Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildCoverageAndDisclaimerCard(MlFloodPredictionModel pred) {
    return Container(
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
            'MODEL COVERAGE & PROTOTYPE NOTICE',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 8),
          Text(
            pred.coverageNote,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: pred.withinTrainingCoverage ? const Color(0xFF166534) : const Color(0xFF92400E),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            pred.prototypeDisclaimer,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
          ),
        ],
      ),
    );
  }
}
