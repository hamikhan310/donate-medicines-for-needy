// lib/screens/staff/staff_profile_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../session.dart';
import '../../theme_colors.dart';
import '../auth/login_screen.dart';
import '../../config.dart';

class StaffProfileScreen extends StatefulWidget {
  const StaffProfileScreen({super.key});

  @override
  State<StaffProfileScreen> createState() => _StaffProfileScreenState();
}

class _StaffProfileScreenState extends State<StaffProfileScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  bool isLoading = true;
  String fullName = 'Loading...';
  String email = '';
  String phone = '';
  String city = '';
  String memberSince = '';
  String statLabel = 'Sorted Stock';
  String statValue = '0 units';
  String role = 'Staff';

  @override
  void initState() {
    super.initState();
    fetchProfileData();
  }

  Future<String> _resolveSessionEmailAndRole() async {
    await UserSession.loadSession();
    final prefs = await SharedPreferences.getInstance();

    final prefsEmail =
        (prefs.getString('email') ??
                prefs.getString('user_email') ??
                prefs.getString('loggedInEmail') ??
                '')
            .trim();
    final sessionEmail = (UserSession.loggedInEmail ?? '').trim();
    final resolvedEmail = sessionEmail.isNotEmpty ? sessionEmail : prefsEmail;

    final prefsRole =
        (prefs.getString('role') ??
                prefs.getString('role_name') ??
                prefs.getString('user_role') ??
                '')
            .trim();
    if (prefsRole.isNotEmpty) {
      role = prefsRole;
    }

    return resolvedEmail;
  }

  Future<void> fetchProfileData() async {
    try {
      final currentEmail = await _resolveSessionEmailAndRole();
      if (currentEmail.isEmpty) {
        if (mounted) setState(() => isLoading = false);
        return;
      }

      final url = Uri.parse(
        '$baseUrl/api/staff/profile/${Uri.encodeComponent(currentEmail)}',
      );
      final response = await http.get(url);

      if (!mounted) return;
      if (response.statusCode == 200 && response.body.trim().startsWith('{')) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          setState(() {
            fullName = data['full_name'] ?? 'Staff';
            email = data['email'] ?? currentEmail;
            phone = data['phone'] ?? 'N/A';
            city = data['city'] ?? 'N/A';
            memberSince = data['member_since'] ?? 'N/A';
            statLabel = data['stat_label'] ?? 'Sorted Stock';
            statValue = data['stat_value'] ?? '0 units';
            role = data['role'] ?? role;
            isLoading = false;
          });
          return;
        }
      }
      setState(() => isLoading = false);
    } catch (_) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _handleLogout() async {
    await UserSession.clearSession();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.teal,
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppPalette.white),
            )
          : SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        if (Navigator.canPop(context)) ...[
                          InkWell(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppPalette.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.arrow_back_ios_new,
                                color: AppPalette.white,
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                        ],
                        const Text(
                          'Profile',
                          style: TextStyle(
                            color: AppPalette.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    alignment: Alignment.center,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppPalette.white.withValues(alpha: 0.5),
                              width: 2,
                            ),
                          ),
                          child: const CircleAvatar(
                            radius: 35,
                            backgroundColor: AppPalette.yellow,
                            child: Icon(
                              Icons.badge_outlined,
                              size: 40,
                              color: AppPalette.black,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          fullName,
                          style: const TextStyle(
                            color: AppPalette.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            role,
                            style: const TextStyle(
                              color: AppPalette.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(
                        color: AppPalette.white,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(30),
                          topRight: Radius.circular(30),
                        ),
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Account Details',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(color: AppPalette.line),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    _DetailRow(label: 'Email', value: email),
                                    const Divider(),
                                    _DetailRow(label: 'Phone', value: phone),
                                    const Divider(),
                                    _DetailRow(
                                      label: 'Member Since',
                                      value: memberSince,
                                    ),
                                    const Divider(),
                                    _DetailRow(
                                      label: statLabel,
                                      value: statValue,
                                    ),
                                    const Divider(),
                                    _DetailRow(label: 'City', value: city),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 30),
                            InkWell(
                              onTap: _handleLogout,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.pink,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.logout,
                                      color: AppPalette.redText,
                                      size: 18,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Logout',
                                      style: TextStyle(
                                        color: AppPalette.redText,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppPalette.grey, fontSize: 14),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppPalette.black,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
