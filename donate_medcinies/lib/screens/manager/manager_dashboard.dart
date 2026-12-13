import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../session.dart';
import '../../theme_colors.dart';
import 'manager_donations_screen.dart';
import 'manager_warehouse_screen.dart';
import 'manager_orders_screen.dart';
import 'manager_staff_screen.dart';
import 'manager_staff_requests_screen.dart';
import 'manager_profile_screen.dart';
import '../../config.dart';

class ManagerDashboard extends StatefulWidget {
  const ManagerDashboard({super.key});

  @override
  State<ManagerDashboard> createState() => _ManagerDashboardState();
}

class _ManagerDashboardState extends State<ManagerDashboard> {
  final String baseUrl = ApiConfig.baseUrl;

  int _selectedIndex = 0;
  bool _isLoading = true;
  String _city = 'City';

  int _warehouseStock = 0;
  int _incomingDonorRequests = 0;
  int _pendingOrders = 0;
  int _activeStaff = 0;
  int _pendingRequests = 0;
  List _recentOrders = [];

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  int _parseInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim()) ?? fallback;
  }

  Future<void> _fetchDashboardData() async {
    setState(() => _isLoading = true);
    try {
      if (UserSession.loggedInEmail == null ||
          UserSession.loggedInEmail!.trim().isEmpty) {
        await UserSession.loadSession();
      }
      final email = Uri.encodeComponent(
        (UserSession.loggedInEmail ?? '').trim(),
      );
      final res = await http.get(
        Uri.parse('$baseUrl/api/manager/dashboard/$email'),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          final Map<String, dynamic> stats =
              data['stats'] is Map<String, dynamic>
              ? Map<String, dynamic>.from(data['stats'])
              : {};

          final int sorted = _parseInt(stats['sorted_stock']);
          final int unsorted = _parseInt(stats['unsorted_stock']);
          final int stockVal =
              stats.containsKey('warehouse_stock') &&
                  stats['warehouse_stock'] != null
              ? _parseInt(stats['warehouse_stock'])
              : (sorted + unsorted);

          final int donorReqCount = _parseInt(
            stats['incoming_donor_requests'] ??
                stats['pending_donations'] ??
                stats['donor_requests_count'] ??
                data['incoming_donor_requests'] ??
                data['pending_donations_count'] ??
                0,
          );

          if (!mounted) return;
          setState(() {
            _city =
                (data['manager']?['city'] ??
                        data['city_name'] ??
                        stats['city_name'] ??
                        _city)
                    .toString();
            _warehouseStock = stockVal;
            _incomingDonorRequests = donorReqCount;
            _pendingOrders = _parseInt(stats['pending_orders']);
            _activeStaff = _parseInt(
              stats['active_staff'] ?? stats['active_riders'],
            );
            _pendingRequests = _parseInt(
              stats['pending_requests'] ?? stats['pending_staff_requests'],
            );
            _recentOrders = data['recent_orders'] is List
                ? data['recent_orders']
                : [];
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading manager dashboard: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatNumber(int number) {
    final str = number.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return str.replaceAllMapped(reg, (Match m) => '${m[1]},');
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (!mounted) return;
    setState(() => _selectedIndex = 0);
    _fetchDashboardData();
  }

  void _showStaffRoleSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  'Select Staff Role',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2226),
                  ),
                ),
                const SizedBox(height: 14),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  tileColor: const Color(0xFFEAF2FF),
                  leading: const Icon(
                    Icons.two_wheeler_rounded,
                    color: Color(0xFF2563EB),
                    size: 28,
                  ),
                  title: const Text(
                    'Riders',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Color(0xFF1F2226),
                    ),
                  ),
                  subtitle: const Text('View active riders'),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF2563EB),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _openScreen(
                      const ManagerStaffScreen(
                        roleName: 'rider',
                        title: 'Riders',
                        roleIcon: Icons.two_wheeler_rounded,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  tileColor: const Color(0xFFEAF7F5),
                  leading: Icon(
                    Icons.local_shipping_rounded,
                    color: AppPalette.teal,
                    size: 28,
                  ),
                  title: const Text(
                    'Dispatchers',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Color(0xFF1F2226),
                    ),
                  ),
                  subtitle: const Text('View active dispatchers'),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: AppPalette.teal,
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _openScreen(
                      const ManagerStaffScreen(
                        roleName: 'dispatcher',
                        title: 'Dispatchers',
                        roleIcon: Icons.local_shipping_rounded,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  tileColor: const Color(0xFFF3EEFF),
                  leading: const Icon(
                    Icons.inventory_rounded,
                    color: Color(0xFF7C3AED),
                    size: 28,
                  ),
                  title: const Text(
                    'Sorters',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Color(0xFF1F2226),
                    ),
                  ),
                  subtitle: const Text('View active sorters'),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF7C3AED),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _openScreen(
                      const ManagerStaffScreen(
                        roleName: 'sorter',
                        title: 'Sorters',
                        roleIcon: Icons.inventory_rounded,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FA),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(
              top: 48,
              left: 22,
              right: 22,
              bottom: 24,
            ),
            color: AppPalette.teal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Warehouse Manager - $_city',
                      style: const TextStyle(
                        color: Color(0xFFD1EAE4),
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Dashboard',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
                InkWell(
                  onTap: () => _openScreen(const ManagerProfileScreen()),
                  borderRadius: BorderRadius.circular(25),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2B8C78),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(color: AppPalette.teal),
                  )
                : RefreshIndicator(
                    onRefresh: _fetchDashboardData,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () =>
                                _openScreen(const ManagerDonationsScreen()),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF7F5),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppPalette.teal.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.volunteer_activism_rounded,
                                    color: AppPalette.teal,
                                    size: 26,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Incoming Donor Requests',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppPalette.teal,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _incomingDonorRequests > 0
                                          ? AppPalette.teal
                                          : AppPalette.teal.withValues(
                                              alpha: 0.15,
                                            ),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      _formatNumber(_incomingDonorRequests),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: _incomingDonorRequests > 0
                                            ? Colors.white
                                            : AppPalette.teal,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppPalette.teal,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          Row(
                            children: [
                              Expanded(
                                child: _buildStatCard(
                                  icon: Icons.inventory_2_rounded,
                                  iconColor: AppPalette.teal,
                                  value: _formatNumber(_warehouseStock),
                                  label: 'Warehouse Stock',
                                  bgColor: const Color(0xFFEAF7F5),
                                  textColor: AppPalette.teal,
                                  onTap: () => _openScreen(
                                    const ManagerWarehouseScreen(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _buildStatCard(
                                  icon: Icons.hourglass_bottom_rounded,
                                  iconColor: const Color(0xFFD9822B),
                                  value: _formatNumber(_pendingOrders),
                                  label: 'Pending Orders',
                                  bgColor: const Color(0xFFFFF7DF),
                                  textColor: const Color(0xFFD9822B),
                                  onTap: () =>
                                      _openScreen(const ManagerOrdersScreen()),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: _buildStatCard(
                                  icon: Icons.badge_rounded,
                                  iconColor: const Color(0xFF2563EB),
                                  value: _formatNumber(_activeStaff),
                                  label: 'Active Staff',
                                  bgColor: const Color(0xFFEAF2FF),
                                  textColor: const Color(0xFF2563EB),
                                  onTap: _showStaffRoleSelector,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _buildStatCard(
                                  icon: Icons.person_add_alt_1_rounded,
                                  iconColor: const Color(0xFF7C3AED),
                                  value: _formatNumber(_pendingRequests),
                                  label: 'Staff Requests',
                                  bgColor: const Color(0xFFF3EEFF),
                                  textColor: const Color(0xFF7C3AED),
                                  onTap: () => _openScreen(
                                    const ManagerStaffRequestsScreen(),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 24),
                          const Text(
                            'Recent Warehouse Orders',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1F2226),
                            ),
                          ),
                          const SizedBox(height: 12),

                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.03),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: _recentOrders.isEmpty
                                ? const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Text(
                                      'No recent warehouse orders yet.',
                                      style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 14,
                                      ),
                                    ),
                                  )
                                : Column(
                                    children: _recentOrders.map((order) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEAF7F5),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Icon(
                                                Icons.local_hospital_rounded,
                                                color: AppPalette.teal,
                                                size: 22,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    (order['ngo_name'] ??
                                                            'NGO Request')
                                                        .toString(),
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 14,
                                                      color: Color(0xFF1F2226),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    'Order #${order['request_id'] ?? ''}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEAF7F5),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                (order['status'] ?? 'pending')
                                                    .toString(),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: AppPalette.teal,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),

      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: (i) {
            setState(() => _selectedIndex = i);
            if (i == 1) {
              _openScreen(const ManagerWarehouseScreen());
            } else if (i == 2) {
              _openScreen(const ManagerOrdersScreen());
            } else if (i == 3) {
              _openScreen(const ManagerProfileScreen());
            }
          },
          backgroundColor: Colors.white,
          elevation: 0,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: AppPalette.teal,
          unselectedItemColor: const Color(0xFF8C939D),
          selectedFontSize: 12,
          unselectedFontSize: 12,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.inventory_2_outlined),
              label: 'Warehouse',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.local_hospital_outlined),
              label: 'Orders',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
    required Color bgColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 126,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: iconColor, size: 28),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: textColor.withValues(alpha: 0.85),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: textColor.withValues(alpha: 0.8),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
