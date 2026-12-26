import 'package:flutter/material.dart';
import 'app.dart';
import 'core/constants/app_constants.dart';
import 'core/services/api_service.dart';
import 'core/services/storage_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize offline persistent storage
  final storageService = await StorageService.init();

  // Initialize API service connecting live to Django REST backend
  final apiService = ApiService(
    useMockData: storageService.getUseMockData(),
    baseUrl: storageService.getApiBaseUrl() ?? AppConstants.defaultApiBaseUrl,
  );

  runApp(
    FloodGuardApp(
      storageService: storageService,
      apiService: apiService,
    ),
  );
}
