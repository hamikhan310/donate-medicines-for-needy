// lib/screens/supervisor/supervisor_profile_screen.dart

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../session.dart';
import '../../theme_colors.dart';
import '../auth/login_screen.dart';
import '../../config.dart';
import '../auth/update_profile_screen.dart';

class SupervisorProfileScreen extends StatefulWidget {
  const SupervisorProfileScreen({super.key});

  @override
  State<SupervisorProfileScreen> createState() =>
      _SupervisorProfileScreenState();
}

class _SupervisorProfileScreenState extends State<SupervisorProfileScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  bool isLoading = true;
  String fullName = 'Loading...';
  String email = '';
  String phone = '';
  String city = '';
  String memberSince = '';
  String statLabel = 'Access Level';
  String statValue = 'All Warehouses';
  String role = 'System Supervisor';
  String activeWarehouses = '0';
  String totalManagers = '0';
  String officeAddress = 'Head Office';
  String officeCoordinates = 'N/A';

  @override
  void initState() {
    super.initState();
    fetchProfileData();
  }

  Future<void> fetchProfileData() async {
    try {
      await UserSession.loadSession();
      final currentEmail = UserSession.loggedInEmail ?? '';
      final url = Uri.parse(
        '$baseUrl/api/supervisor-profile?email=${Uri.encodeComponent(currentEmail)}',
      );
      final response = await http.get(url);

      if (!mounted) return;
      if (response.statusCode == 200 && response.body.trim().startsWith('{')) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          setState(() {
            fullName = (data['full_name'] ?? 'Supervisor').toString();
            email = (data['email'] ?? currentEmail).toString();
            phone = (data['phone'] ?? 'N/A').toString();
            city = (data['city'] ?? 'Headquarters').toString();
            memberSince = (data['member_since'] ?? 'N/A').toString();
            statLabel = (data['stat_label'] ?? 'Access Level').toString();
            statValue = (data['stat_value'] ?? 'All Warehouses').toString();
            role = (data['role'] ?? 'System Supervisor').toString();
            activeWarehouses = (data['active_warehouses'] ?? '0').toString();
            totalManagers = (data['total_managers'] ?? '0').toString();
            officeAddress = (data['office_address'] ?? city).toString();
            officeCoordinates = (data['office_coordinates'] ?? 'N/A')
                .toString();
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

  Future<void> openUpdateProfile() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const UpdateProfileScreen()),
    );

    if (updated == true && mounted) {
      setState(() => isLoading = true);
      await fetchProfileData();
    }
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
                              Icons.admin_panel_settings,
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
                            const SizedBox(height: 18),
                            const Text(
                              'Network & Office Details',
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
                                    _DetailRow(
                                      label: 'Active Warehouses',
                                      value: activeWarehouses,
                                    ),
                                    const Divider(),
                                    _DetailRow(
                                      label: 'Warehouse Managers',
                                      value: totalManagers,
                                    ),
                                    const Divider(),
                                    _DetailRow(
                                      label: 'Office Address',
                                      value: officeAddress,
                                    ),
                                    const Divider(),
                                    _DetailRow(
                                      label: 'Coordinates',
                                      value: officeCoordinates,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: openUpdateProfile,
                                icon: const Icon(Icons.edit),
                                label: const Text('Update Profile'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppPalette.teal,
                                  foregroundColor: AppPalette.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: () async {
                                await UserSession.clearSession();
                                if (!mounted) return;
                                Navigator.pushAndRemoveUntil(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const LoginScreen(),
                                  ),
                                  (route) => false,
                                );
                              },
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
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppPalette.grey, fontSize: 14),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppPalette.black,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
