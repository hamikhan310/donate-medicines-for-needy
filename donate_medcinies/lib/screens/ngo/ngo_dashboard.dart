// lib/screens/ngo/ngo_dashboard.dart

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../theme_colors.dart';
import '../../session.dart';
import 'bulk_requisition_screen.dart';
import 'order_tracking_screen.dart';
import 'ngo_profile_screen.dart';
import '../../config.dart';

class NgoDashboard extends StatefulWidget {
  const NgoDashboard({super.key});

  @override
  State<NgoDashboard> createState() => _NgoDashboardState();
}

class _NgoDashboardState extends State<NgoDashboard> {
  final String baseUrl = ApiConfig.baseUrl;
  int _selectedIndex = 0;
  String _orderFilter = 'all'; // 'all' | 'pending' | 'in_transit' | 'delivered'
  bool isLoading = true;

  String ngoName = 'ABC Welfare Trust';
  String ngoEmail = '';

  int myOrdersCount = 0;
  int pendingCount = 0;
  int deliveredCount = 0;
  int inTransitCount = 0;

  List orders = [];

  @override
  void initState() {
    super.initState();
    _loadNgoData();
  }

  Future<void> _loadNgoData() async {
    setState(() => isLoading = true);
    try {
      if (UserSession.loggedInEmail == null ||
          UserSession.loggedInEmail!.isEmpty) {
        await UserSession.loadSession();
      }
      final email = UserSession.loggedInEmail ?? '';
      ngoEmail = email;

      final url = Uri.parse(
        '$baseUrl/api/ngo/dashboard?email=${Uri.encodeComponent(email)}',
      );
      final response = await http.get(url);

      if (!mounted) return;
      if (response.statusCode == 200 && response.body.trim().startsWith('{')) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final ngo = data['ngo'] ?? {};
          final stats = data['stats'] ?? {};
          setState(() {
            ngoName = (ngo['name'] ?? 'ABC Welfare Trust').toString();
            ngoEmail = (ngo['email'] ?? email).toString();

            myOrdersCount = stats['my_orders'] ?? 0;
            pendingCount = stats['pending'] ?? 0;
            deliveredCount = stats['delivered'] ?? 0;
            inTransitCount = stats['in_transit'] ?? 0;

            orders = List.from(data['orders'] ?? []);
          });
        }
      }
    } catch (_) {
      // Offline fallback
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  String _classifyStatus(dynamic rawStatus) {
    final st = (rawStatus ?? '').toString().trim().toLowerCase();
    if (st == 'delivered' || st == 'completed') {
      return 'delivered';
    }
    if (st == 'rejected' || st == 'cancelled' || st == 'declined') {
      return 'rejected';
    }
    if (st == 'in transit' ||
        st == 'in_transit' ||
        st == 'collected' ||
        st == 'picked' ||
        st == 'picked_up' ||
        st == 'pickedup' ||
        st == 'en_route') {
      return 'in_transit';
    }
    return 'pending';
  }

  List get _filteredOrders {
    if (_orderFilter == 'all') return orders;
    return orders
        .where((o) => _classifyStatus(o['status']) == _orderFilter)
        .toList();
  }

  String get _ordersPageTitle {
    switch (_orderFilter) {
      case 'pending':
        return 'Pending Orders';
      case 'in_transit':
        return 'In Transit Orders';
      case 'delivered':
        return 'Delivered Orders';
      default:
        return 'My Orders';
    }
  }

  void _openFilteredOrders(String filter) {
    setState(() {
      _orderFilter = filter;
      _selectedIndex = 2;
    });
  }

  void _openBulkRequisition() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BulkRequisitionScreen()),
    );
    _loadNgoData();
  }

  Widget _filterChip(String label, String filterKey, int count) {
    final bool active = _orderFilter == filterKey;
    return ChoiceChip(
      label: Text('$label ($count)'),
      selected: active,
      selectedColor: AppPalette.teal,
      backgroundColor: AppPalette.fieldBg,
      labelStyle: TextStyle(
        color: active ? AppPalette.white : AppPalette.black,
        fontWeight: active ? FontWeight.w600 : FontWeight.normal,
        fontSize: 12.5,
      ),
      onSelected: (_) => setState(() => _orderFilter = filterKey),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget currentBody;

    if (_selectedIndex == 0) {
      // TAB 0: HOME
      currentBody = RefreshIndicator(
        color: AppPalette.teal,
        onRefresh: _loadNgoData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              // Top Teal Header
              Container(
                color: AppPalette.teal,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Welcome',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ngoName,
                              style: const TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                                color: AppPalette.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.local_hospital_outlined,
                          color: AppPalette.white,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Row 1: My Orders & Pending
                    Row(
                      children: [
                        Expanded(
                          child: _NgoStatCard(
                            icon: Icons.assignment_outlined,
                            count: myOrdersCount,
                            label: 'My Orders',
                            background: AppPalette.blue,
                            textColor: AppPalette.blueText,
                            onTap: () => _openFilteredOrders('all'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _NgoStatCard(
                            icon: Icons.hourglass_empty,
                            count: pendingCount,
                            label: 'Pending',
                            background: AppPalette.yellow,
                            textColor: AppPalette.orangeText,
                            onTap: () => _openFilteredOrders('pending'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 2: Delivered & In Transit
                    Row(
                      children: [
                        Expanded(
                          child: _NgoStatCard(
                            icon: Icons.check_box_outlined,
                            count: deliveredCount,
                            label: 'Delivered',
                            background: AppPalette.green,
                            textColor: AppPalette.greenText,
                            onTap: () => _openFilteredOrders('delivered'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _NgoStatCard(
                            icon: Icons.local_shipping_outlined,
                            count: inTransitCount,
                            label: 'In Transit',
                            background: const Color(0xFFF3F0FF),
                            textColor: const Color(0xFF5A45D6),
                            onTap: () => _openFilteredOrders('in_transit'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // + Request Medicines CTA Button
                    InkWell(
                      onTap: _openBulkRequisition,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: double.infinity,
                        height: 54,
                        decoration: BoxDecoration(
                          color: AppPalette.teal,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Center(
                          child: Text(
                            '+  Request Medicines',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppPalette.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Recent Orders',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppPalette.black,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (orders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          'No medicine requisitions yet.',
                          style: TextStyle(color: AppPalette.grey),
                        ),
                      )
                    else
                      for (int i = 0; i < orders.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _NgoOrderTile(
                            order: Map.from(orders[i]),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => OrderTrackingScreen(
                                    order: Map.from(orders[i]),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else if (_selectedIndex == 1) {
      // TAB 1: BULK REQUISITION
      currentBody = const BulkRequisitionScreen();
    } else if (_selectedIndex == 2) {
      // TAB 2: FILTERED ORDERS
      final displayedOrders = _filteredOrders;
      currentBody = Column(
        children: [
          Container(
            width: double.infinity,
            color: AppPalette.teal,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: SafeArea(
              bottom: false,
              child: Text(
                _ordersPageTitle,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppPalette.white,
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
            child: Row(
              children: [
                _filterChip('All', 'all', myOrdersCount),
                const SizedBox(width: 8),
                _filterChip('Pending', 'pending', pendingCount),
                const SizedBox(width: 8),
                _filterChip('In Transit', 'in_transit', inTransitCount),
                const SizedBox(width: 8),
                _filterChip('Delivered', 'delivered', deliveredCount),
              ],
            ),
          ),
          Expanded(
            child: displayedOrders.isEmpty
                ? Center(
                    child: Text(
                      'No ${_ordersPageTitle.toLowerCase()} found.',
                      style: const TextStyle(color: AppPalette.grey),
                    ),
                  )
                : RefreshIndicator(
                    color: AppPalette.teal,
                    onRefresh: _loadNgoData,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(20),
                      itemCount: displayedOrders.length,
                      itemBuilder: (context, index) {
                        final ord = Map.from(displayedOrders[index]);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _NgoOrderTile(
                            order: ord,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      OrderTrackingScreen(order: ord),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      );
    } else {
      // TAB 3: PROFILE
      currentBody = const NgoProfileScreen();
    }

    return Scaffold(
      backgroundColor: AppPalette.white,
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppPalette.teal),
            )
          : Column(
              children: [
                Expanded(child: currentBody),
                Container(
                  decoration: const BoxDecoration(
                    color: AppPalette.white,
                    border: Border(top: BorderSide(color: AppPalette.line)),
                  ),
                  padding: const EdgeInsets.only(top: 8, bottom: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _NgoNavButton(
                        icon: Icons.home,
                        label: 'Home',
                        active: _selectedIndex == 0,
                        onTap: () => setState(() => _selectedIndex = 0),
                      ),
                      _NgoNavButton(
                        icon: Icons.medication_outlined,
                        label: 'Request',
                        active: _selectedIndex == 1,
                        onTap: () => setState(() => _selectedIndex = 1),
                      ),
                      _NgoNavButton(
                        icon: Icons.assignment_outlined,
                        label: 'Orders',
                        active: _selectedIndex == 2,
                        onTap: () => _openFilteredOrders('all'),
                      ),
                      _NgoNavButton(
                        icon: Icons.person_outline,
                        label: 'Profile',
                        active: _selectedIndex == 3,
                        onTap: () => setState(() => _selectedIndex = 3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _NgoStatCard extends StatelessWidget {
  const _NgoStatCard({
    required this.icon,
    required this.count,
    required this.label,
    required this.background,
    required this.textColor,
    required this.onTap,
  });

  final IconData icon;
  final int count;
  final String label;
  final Color background;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 144,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 26, color: textColor),
            const Spacer(),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 13, color: textColor),
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: textColor),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NgoOrderTile extends StatelessWidget {
  const _NgoOrderTile({required this.order, required this.onTap});

  final Map order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final code = (order['order_code'] ?? '#NGO204').toString();
    final meds = (order['medicines_summary'] ?? 'Panadol, Vitamin D, ORS')
        .toString();
    final status = (order['status'] ?? 'Pending').toString();
    final stLower = status.trim().toLowerCase();

    final isDelivered = stLower == 'delivered' || stLower == 'completed';
    final isRejected =
        stLower == 'rejected' ||
        stLower == 'cancelled' ||
        stLower == 'declined';
    final isInTransit =
        stLower == 'in transit' ||
        stLower == 'in_transit' ||
        stLower == 'collected' ||
        stLower == 'picked' ||
        stLower == 'picked_up' ||
        stLower == 'pickedup' ||
        stLower == 'en_route';

    final Color badgeBg = isDelivered
        ? AppPalette.green
        : isRejected
        ? Colors.red.shade50
        : isInTransit
        ? const Color(0xFFF3F0FF)
        : AppPalette.yellow;

    final Color badgeText = isDelivered
        ? AppPalette.greenText
        : isRejected
        ? Colors.red
        : isInTransit
        ? const Color(0xFF5A45D6)
        : AppPalette.orangeText;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppPalette.white,
          border: Border.all(color: AppPalette.line),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Order $code',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meds,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppPalette.grey,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                status,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: badgeText,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 18, color: AppPalette.grey),
          ],
        ),
      ),
    );
  }
}

class _NgoNavButton extends StatelessWidget {
  const _NgoNavButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = active ? AppPalette.teal : AppPalette.grey;
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 24, color: color),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 11, color: color)),
        ],
      ),
    );
  }
}
