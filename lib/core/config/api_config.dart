import 'app_flavor.dart';

class ApiConfig {
  static String get defaultBaseUrl => FlavorConfig.baseUrl;
  static String get baseUrl => FlavorConfig.baseUrl;

  static bool isTrustedOrigin(Uri uri) {
    final base = Uri.parse(baseUrl);
    return uri.scheme == 'https' &&
        base.scheme == 'https' &&
        uri.userInfo.isEmpty &&
        uri.host == base.host &&
        uri.port == base.port;
  }

  static Future<void> loadSavedBaseUrl() async {}
}
