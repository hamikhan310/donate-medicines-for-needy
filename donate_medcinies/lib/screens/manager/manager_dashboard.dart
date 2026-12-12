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

  int _pendingDonations = 0;
  int _warehouseStock = 0;
  int _pendingOrders = 0;
  int _activeRiders = 0;
  int _pendingRequests = 0;
  List _recentOrders = [];

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  Future<void> _fetchDashboardData() async {
    setState(() => _isLoading = true);
    try {
      if (UserSession.loggedInEmail == null) {
        await UserSession.loadSession();
      }
      final email = Uri.encodeComponent(UserSession.loggedInEmail ?? '');
      final res = await http.get(
        Uri.parse('$baseUrl/api/manager/dashboard/$email'),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          final stats = data['stats'] ?? {};
          final int sorted = stats['sorted_stock'] ?? 0;
          final int unsorted = stats['unsorted_stock'] ?? 0;

          setState(() {
            _city = (data['manager']?['city'] ?? data['city_name'] ?? _city)
                .toString();
            _pendingDonations = stats['pending_donations'] ?? 0;
            _warehouseStock = stats['warehouse_stock'] ?? (sorted + unsorted);
            _pendingOrders = stats['pending_orders'] ?? 0;
            _activeRiders =
                stats['active_riders'] ?? stats['active_staff'] ?? 0;
            _pendingRequests =
                stats['pending_requests'] ??
                stats['pending_staff_requests'] ??
                0;
            _recentOrders = data['recent_orders'] ?? [];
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
                                      'Incoming Donor Requests ',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppPalette.teal,
                                      ),
                                    ),
                                  ),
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
                                  icon: Icons.two_wheeler_rounded,
                                  iconColor: const Color(0xFF2563EB),
                                  value: _formatNumber(_activeRiders),
                                  label: 'Active Riders',
                                  bgColor: const Color(0xFFEAF2FF),
                                  textColor: const Color(0xFF2563EB),
                                  onTap: () => _openScreen(
                                    const ManagerStaffScreen(
                                      roleName: 'rider',
                                      title: 'Riders',
                                      roleIcon: Icons.two_wheeler_rounded,
                                    ),
                                  ),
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
                            'Quick Actions',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1F2226),
                            ),
                          ),
                          const SizedBox(height: 14),

                          Row(
                            children: [
                              Expanded(
                                child: _buildActionCard(
                                  icon: Icons.volunteer_activism_rounded,
                                  iconColor: AppPalette.teal,
                                  title: 'Donations ($_pendingDonations)',
                                  onTap: () => _openScreen(
                                    const ManagerDonationsScreen(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildActionCard(
                                  icon: Icons.inventory_2_rounded,
                                  iconColor: const Color(0xFF8D5524),
                                  title: 'Warehouse',
                                  onTap: () => _openScreen(
                                    const ManagerWarehouseScreen(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildActionCard(
                                  icon: Icons.local_hospital_rounded,
                                  iconColor: AppPalette.teal,
                                  title: 'NGO Orders',
                                  onTap: () =>
                                      _openScreen(const ManagerOrdersScreen()),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          Row(
                            children: [
                              Expanded(
                                child: _buildActionCard(
                                  icon: Icons.two_wheeler_rounded,
                                  iconColor: const Color(0xFFE53935),
                                  title: 'Riders',
                                  onTap: () => _openScreen(
                                    const ManagerStaffScreen(
                                      roleName: 'rider',
                                      title: 'Riders',
                                      roleIcon: Icons.two_wheeler_rounded,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildActionCard(
                                  icon: Icons.category_rounded,
                                  iconColor: const Color(0xFFD9822B),
                                  title: 'Sorters',
                                  onTap: () => _openScreen(
                                    const ManagerStaffScreen(
                                      roleName: 'sorter',
                                      title: 'Sorters',
                                      roleIcon: Icons.category_rounded,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildActionCard(
                                  icon: Icons.local_shipping_rounded,
                                  iconColor: const Color(0xFF2563EB),
                                  title: 'Dispatchers',
                                  onTap: () => _openScreen(
                                    const ManagerStaffScreen(
                                      roleName: 'dispatcher',
                                      title: 'Dispatchers',
                                      roleIcon: Icons.local_shipping_rounded,
                                    ),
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

  Widget _buildActionCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 98,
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 30, color: iconColor),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1F2226),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
