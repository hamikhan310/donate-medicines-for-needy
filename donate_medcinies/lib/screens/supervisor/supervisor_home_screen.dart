// lib/screens/supervisor/supervisor_home_screen.dart

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../theme_colors.dart';
import 'warehouse_managers_screen.dart';
import 'manager_requests_screen.dart';
import 'city_transfers_screen.dart';
import 'profile.dart';
import '../../config.dart';
class _CityManagerItem {
  final int cityId;
  final String cityName;
  final String managerName;
  final int pendingCount;

  _CityManagerItem({
    required this.cityId,
    required this.cityName,
    required this.managerName,
    required this.pendingCount,
  });

  factory _CityManagerItem.fromJson(Map<String, dynamic> json) {
    return _CityManagerItem(
      cityId: json['city_id'] ?? 0,
      cityName: json['city_name'] ?? '',
      managerName: json['manager_name'] ?? 'Not Assigned',
      pendingCount: json['pending_count'] ?? 0,
    );
  }
}

class SupervisorHomeScreen extends StatefulWidget {
  const SupervisorHomeScreen({super.key});

  @override
  State<SupervisorHomeScreen> createState() => _SupervisorHomeScreenState();
}

class _SupervisorHomeScreenState extends State<SupervisorHomeScreen> {
  final String baseUrl = ApiConfig.baseUrl;

  bool isLoading = true;
  int citiesCount = 0;
  int activeManagersCount = 0;
  int managerRequestsCount = 0;
  int cityTransfersCount = 0;
  List<_CityManagerItem> cityList = [];

  @override
  void initState() {
    super.initState();
    fetchSupervisorHome();
  }

  Future<void> fetchSupervisorHome() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/supervisor-home'),
      );
      final data = jsonDecode(response.body);

      if (!mounted) return;
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          citiesCount = data['counts']['cities'] ?? 0;
          activeManagersCount = data['counts']['active_managers'] ?? 0;
          managerRequestsCount = data['counts']['manager_requests'] ?? 0;
          cityTransfersCount = data['counts']['city_transfers'] ?? 0;
          cityList = (data['cities'] as List)
              .map((item) => _CityManagerItem.fromJson(item))
              .toList();
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void openManagersScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const WarehouseManagersScreen()),
    ).then((_) => fetchSupervisorHome());
  }

  void openManagerRequestsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ManagerRequestsScreen()),
    ).then((_) => fetchSupervisorHome());
  }

  void openCityTransfersScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CityTransfersScreen()),
    ).then((_) => fetchSupervisorHome());
  }

  void openProfileScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SupervisorProfileScreen()),
    ).then((_) => fetchSupervisorHome());
  }

  Widget buildStatCard({
    required IconData icon,
    required Color iconBgColor,
    required int count,
    required String label,
    required Color cardBg,
    required Color textColor,
    required bool showArrow,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 22, color: textColor),
            ),
            const SizedBox(height: 18),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
                if (showArrow)
                  Icon(Icons.chevron_right, size: 18, color: textColor),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget buildCityCard(_CityManagerItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: openManagersScreen,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: AppPalette.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppPalette.line),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.cityName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Manager: ${item.managerName}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppPalette.grey,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.yellow,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${item.pendingCount} pending',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppPalette.orangeText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildNavItem({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final Color color = isActive ? AppPalette.teal : AppPalette.grey;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.white,
      body: Column(
        children: [
          // Top Teal Header
          Container(
            width: double.infinity,
            color: AppPalette.teal,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: SafeArea(
              bottom: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Admin - Supervisor of all managers',
                        style: TextStyle(fontSize: 13.5, color: Colors.white70),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'All Cities',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: AppPalette.white,
                        ),
                      ),
                    ],
                  ),
                  InkWell(
                    onTap: openProfileScreen,
                    borderRadius: BorderRadius.circular(25),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppPalette.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Icon(
                        Icons.person,
                        color: AppPalette.white,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Body Content
          Expanded(
            child: RefreshIndicator(
              color: AppPalette.teal,
              onRefresh: fetchSupervisorHome,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: isLoading
                    ? const Padding(
                        padding: EdgeInsets.only(top: 60),
                        child: Center(
                          child: Text(
                            'Loading dashboard...',
                            style: TextStyle(
                              fontSize: 15,
                              color: AppPalette.grey,
                            ),
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: buildStatCard(
                                  icon: Icons.location_city,
                                  iconBgColor: AppPalette.teal.withValues(
                                    alpha: 0.12,
                                  ),
                                  count: citiesCount,
                                  label: 'Cities',
                                  cardBg: AppPalette.mint,
                                  textColor: AppPalette.teal,
                                  showArrow: false,
                                  onTap: () {},
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: buildStatCard(
                                  icon: Icons.person,
                                  iconBgColor: AppPalette.blueText.withValues(
                                    alpha: 0.12,
                                  ),
                                  count: activeManagersCount,
                                  label: 'Active Managers',
                                  cardBg: AppPalette.blue,
                                  textColor: AppPalette.blueText,
                                  showArrow: true,
                                  onTap: openManagersScreen,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: buildStatCard(
                                  icon: Icons.edit_note,
                                  iconBgColor: AppPalette.orangeText.withValues(
                                    alpha: 0.12,
                                  ),
                                  count: managerRequestsCount,
                                  label: 'Manager Requests',
                                  cardBg: AppPalette.yellow,
                                  textColor: AppPalette.orangeText,
                                  showArrow: true,
                                  onTap: openManagerRequestsScreen,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: buildStatCard(
                                  icon: Icons.local_shipping_outlined,
                                  iconBgColor: const Color(
                                    0xFF6B4EFF,
                                  ).withValues(alpha: 0.12),
                                  count: cityTransfersCount,
                                  label: 'City Transfers',
                                  cardBg: const Color(0xFFF1EEFF),
                                  textColor: const Color(0xFF5B3EE4),
                                  showArrow: true,
                                  onTap: openCityTransfersScreen,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          const Text(
                            'Cities & Managers',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppPalette.black,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (cityList.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Text(
                                'No cities found.',
                                style: TextStyle(color: AppPalette.grey),
                              ),
                            )
                          else
                            for (final item in cityList) buildCityCard(item),
                        ],
                      ),
              ),
            ),
          ),

          // Bottom Navigation Bar
          Container(
            decoration: const BoxDecoration(
              color: AppPalette.white,
              border: Border(top: BorderSide(color: AppPalette.line)),
            ),
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                buildNavItem(
                  icon: Icons.home,
                  label: 'Home',
                  isActive: true,
                  onTap: () {},
                ),
                buildNavItem(
                  icon: Icons.person_outline,
                  label: 'Managers',
                  isActive: false,
                  onTap: openManagersScreen,
                ),
                buildNavItem(
                  icon: Icons.inventory_2_outlined,
                  label: 'Transfers',
                  isActive: false,
                  onTap: openCityTransfersScreen,
                ),
                buildNavItem(
                  icon: Icons.person_outline,
                  label: 'Profile',
                  isActive: false,
                  onTap: openProfileScreen,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
