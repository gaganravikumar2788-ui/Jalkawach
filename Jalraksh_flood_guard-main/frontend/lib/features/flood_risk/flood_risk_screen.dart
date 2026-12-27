import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../providers/ml_prediction_provider.dart';
import '../../widgets/cwc_forecast_card.dart';

class FloodRiskScreen extends StatelessWidget {
  const FloodRiskScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MlPredictionProvider>();
    final name = provider.prediction?.locationName ?? provider.locationSourceLabel;
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('CWC Flood Forecast', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(name, style: const TextStyle(fontSize: 12, color: AppColors.secondary)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          CwcForecastCard(provider: provider),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'CWC forecasts are for monitored river stations. They do not represent a precise flood probability for every GPS point. Follow local CWC, IMD, NDMA, and district authority instructions.',
              style: TextStyle(fontSize: 12, height: 1.4, color: Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );
  }
}
