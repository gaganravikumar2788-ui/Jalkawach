import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../providers/ml_prediction_provider.dart';

class EmergencyAlertsScreen extends StatelessWidget {
  const EmergencyAlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final mlProv = context.watch<MlPredictionProvider>();
    final expAlerts = mlProv.experimentalNotifications;
    final officialAlerts = mlProv.officialAdvisories;

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Flood Alerts & Advisories',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            Text(
              'Official NDMA Feeds & Experimental ML Risk',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Alerts',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () async {
              await Future.wait([
                mlProv.loadSavedAndRegionalPredictions(),
                mlProv.loadOfficialAdvisories(),
              ]);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            mlProv.loadSavedAndRegionalPredictions(),
            mlProv.loadOfficialAdvisories(),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Separation Notice
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: const Text(
                'Official government advisories (NDMA Sachet) and experimental ML risk notifications are shown separately. Official alerts are never fabricated.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.35),
              ),
            ),
            const SizedBox(height: 18),

            // 1. Experimental ML Risk Notifications (High / Severe)
            const Text(
              'EXPERIMENTAL HIGH-RISK NOTIFICATIONS (ML)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: Color(0xFF9A3412),
              ),
            ),
            const SizedBox(height: 8),
            if (expAlerts.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: const Text(
                  'No high or severe experimental ML flood risk detected across your current or monitored locations.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              )
            else
              ...expAlerts.map(
                (n) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${n.locationName}${n.state.isNotEmpty ? ', ${n.state}' : ''}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF991B1B)),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${n.riskCategory} ${n.riskScore.toStringAsFixed(1)}/100',
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${n.isFromSavedLocation ? "Monitored Region" : "Active Location"} • Experimental 24h ML estimate',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF7F1D1D)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Predicted: ${n.timestamp}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF991B1B)),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 20),

            // 2. Official Government Advisories (NDMA Sachet)
            const Text(
              'OFFICIAL GOVERNMENT ADVISORIES (NDMA SACHET)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: Color(0xFF1E40AF),
              ),
            ),
            const SizedBox(height: 8),
            if (!mlProv.officialAdvisoriesAvailable)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Text(
                  mlProv.officialAdvisoriesError ?? 'Official NDMA Sachet feed currently unavailable.',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              )
            else if (officialAlerts.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: const Text(
                  'No active flood/rain advisories currently published on NDMA Sachet.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              )
            else
              ...officialAlerts.map(
                (a) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF93C5FD)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_rounded, color: Color(0xFF1D4ED8), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              a.title,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Color(0xFF1E3A8A)),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDBEAFE),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              a.severity,
                              style: const TextStyle(color: Color(0xFF1E40AF), fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Area: ${a.area}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                      if (a.message.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(a.message, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'Source: ${a.source} • Issued: ${a.effectiveStartTime ?? 'N/A'}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
