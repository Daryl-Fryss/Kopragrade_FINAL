import 'package:flutter/foundation.dart';

class AppConfig {
  // Run with --dart-define=API_BASE_URL=http://192.168.1.10:8000 to use another server
  // (for example a real phone on the same Wi-Fi as your computer).
  static const String _override = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb) {
      // In production the web build is served by the API itself (same origin), so use
      // the address the page was opened from. During local development the app is
      // often served on another port (for example 64010) while the API runs on 8000,
      // so point at the local API in that case.
      final base = Uri.base;
      final origin = base.origin;
      if (origin.isNotEmpty && origin != 'null') {
        final isLocalHost = base.host == 'localhost' || base.host == '127.0.0.1';
        if (isLocalHost && base.port != 8000) return 'http://localhost:8000';
        return origin;
      }
      return 'http://localhost:8000';
    }
    // The Android emulator reaches the computer through 10.0.2.2
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8000';
    return 'http://localhost:8000';
  }

  static const int maxImageBytes = 5 * 1024 * 1024; // same limit as the API (MAX_UPLOAD_MB)

  // Drying-quality classes, from best to worst. Must match the quality_classes table.
  static const List<String> grades = ['Well-Dried', 'Moderately Dried', 'Poorly Dried'];
}
