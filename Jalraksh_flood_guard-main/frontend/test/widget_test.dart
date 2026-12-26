import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jalkawach/app.dart';
import 'package:jalkawach/core/constants/app_constants.dart';
import 'package:jalkawach/core/services/api_service.dart';
import 'package:jalkawach/core/services/storage_service.dart';

void main() {
  testWidgets('App splash screen and navigation smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storageService = await StorageService.init();
    final apiService = ApiService(useMockData: true);

    await tester.pumpWidget(
      JalkawachApp(
        storageService: storageService,
        apiService: apiService,
      ),
    );

    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text('FLOOD DISASTER PREPAREDNESS'), findsOneWidget);

    // Fast forward splash timer and transition into main navigation shell
    await tester.pump(const Duration(milliseconds: 2700));
    await tester.pumpAndSettle();

    // Verify main home dashboard top components are rendered
    expect(find.text('ESTIMATED FLOOD RISK'), findsOneWidget);
  });
}
