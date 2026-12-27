import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../providers/ml_prediction_provider.dart';

class EmergencyAlertsScreen extends StatelessWidget {
  const EmergencyAlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MlPredictionProvider>();
    final advisories = provider.officialAdvisories;
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Flood Alerts & Advisories', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text('Official NDMA Sachet feed', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh official alerts',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => provider.loadOfficialAdvisories(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => provider.loadOfficialAdvisories(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Only notices returned by the official NDMA Sachet feed are listed here. For river-station levels and forecasts, open the CWC Flood Forecast tab.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (!provider.officialAdvisoriesAvailable)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFCA5A5))),
                child: Text(
                  provider.officialAdvisoriesError ?? 'NDMA Sachet feed is unavailable. No alert status is inferred.',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF991B1B)),
                ),
              )
            else if (advisories.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
                child: const Text(
                  'No matching active flood or severe weather notices were returned by NDMA Sachet.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              )
            else
              ...advisories.map((item) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBFDBFE))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.campaign_rounded, color: Color(0xFF1D4ED8), size: 19),
                            const SizedBox(width: 8),
                            Expanded(child: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF1E3A8A)))),
                            Text(item.severity, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(item.area, style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
                        if (item.message.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(item.message, style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.35)),
                        ],
                        const SizedBox(height: 8),
                        Text('Source: ${item.source}${item.effectiveStartTime == null ? '' : ' · ${item.effectiveStartTime}'}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                      ],
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}
