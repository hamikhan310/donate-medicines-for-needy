// lib/session.dart

import 'package:shared_preferences/shared_preferences.dart';

class UserSession {
  static String? loggedInEmail;
  static String? role;

  // Save session when user logs in
  static Future<void> saveSession(String email, String userRole) async {
    loggedInEmail = email;
    role = userRole;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('loggedInEmail', email);
    await prefs.setString('role', userRole);
  }

  // Load session when app starts
  static Future<void> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    loggedInEmail = prefs.getString('loggedInEmail');
    role = prefs.getString('role');
  }

  // Clear session when user logs out
  static Future<void> clearSession() async {
    loggedInEmail = null;
    role = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('loggedInEmail');
    await prefs.remove('role');
  }
}