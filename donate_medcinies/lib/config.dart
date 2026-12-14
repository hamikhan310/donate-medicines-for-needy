// lib/api_config.dart

class ApiConfig {
  // Change only this host/IP when switching targets:
  //for wired use in terminal adb reverse tcp:3000 tcp:3000
  // - Web browser (same PC): 'localhost'
  // - Android emulator / virtual device (same PC): '10.0.2.2'
  // - Physical Android device on same Wi-Fi: your PC IPv4 (e.g. '192.168.1.15')

  static const String baseUrl = 'http://192.168.1.10:3000';
}
