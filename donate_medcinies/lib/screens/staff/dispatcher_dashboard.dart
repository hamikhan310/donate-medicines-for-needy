import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../session.dart';
import '../../theme_colors.dart';
import 'staff_profile.dart';
import '../../config.dart';

class DispatcherDashboard extends StatefulWidget {
  const DispatcherDashboard({super.key});

  @override
  State<DispatcherDashboard> createState() => _DispatcherDashboardState();
}

class _DispatcherDashboardState extends State<DispatcherDashboard> {
  final String baseUrl = ApiConfig.baseUrl;
  bool _isLoading = true;
  int _navIndex = 0; // 0 = Dispatch, 1 = Sorted, 2 = Profile
  String _staffName = 'Dispatcher';
  String _cityName = 'City';
  List<dynamic> _orders = [];
  List<dynamic> _dispatchedOrders = [];
  List<dynamic> _sortedStock = [];
  String _dispatchFilter = 'pending'; // 'pending' or 'dispatched'

  @override
  void initState() {
    super.initState();
    _fetchDispatcherData();
  }

  Future<String> _getSessionEmail() async {
    await UserSession.loadSession();
    final prefs = await SharedPreferences.getInstance();
    final prefsEmail =
        (prefs.getString('email') ??
                prefs.getString('user_email') ??
                prefs.getString('loggedInEmail') ??
                '')
            .trim();
    final sessionEmail = (UserSession.loggedInEmail ?? '').trim();
    return sessionEmail.isNotEmpty ? sessionEmail : prefsEmail;
  }

  bool _isAlreadyDispatchedOrDone(String status) {
    final s = status.trim().toLowerCase();
    return s == 'van_prepared' ||
        s == 'rider_assigned' ||
        s == 'en_route' ||
        s == 'delivered' ||
        s.contains('dispatch') ||
        s.contains('transit') ||
        s.contains('deliver') ||
        s.contains('collect') ||
        s.contains('complet');
  }

  int get _dispatchedCount => _dispatchedOrders.length;

  int get _toDispatchCount => _orders.length;

  int get _sortedUnitsTotal {
    int total = 0;
    for (final s in _sortedStock) {
      total += int.tryParse('${s['quantity'] ?? 0}') ?? 0;
    }
    return total;
  }

  List<dynamic> get _filteredOrders {
    if (_dispatchFilter == 'dispatched') {
      return _dispatchedOrders;
    }
    return _orders;
  }

  Future<void> _fetchDispatcherData() async {
    setState(() => _isLoading = true);
    try {
      final rawEmail = await _getSessionEmail();
      final email = Uri.encodeComponent(rawEmail);
      final res = await http.get(
        Uri.parse('$baseUrl/api/staff/dispatcher/$email'),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          final rawOrders = List<dynamic>.from(data['orders'] ?? []);
          final rawDispatched = List<dynamic>.from(
            data['dispatched_orders'] ?? [],
          );

          final activeOrders = rawOrders
              .where(
                (o) =>
                    !_isAlreadyDispatchedOrDone((o['status'] ?? '').toString()),
              )
              .toList();

          final completedOrders = rawDispatched.isNotEmpty
              ? rawDispatched
              : rawOrders
                    .where(
                      (o) => _isAlreadyDispatchedOrDone(
                        (o['status'] ?? '').toString(),
                      ),
                    )
                    .toList();

          setState(() {
            _staffName = data['staff_name'] ?? _staffName;
            _cityName = data['city_name'] ?? _cityName;
            _orders = activeOrders;
            _dispatchedOrders = completedOrders;
            _sortedStock = List<dynamic>.from(data['sorted_stock'] ?? []);
          });
        }
      }
    } catch (e) {
      debugPrint('Dispatcher dashboard error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkAndDispatchOrder(
    dynamic requestId, {
    bool forceShort = false,
  }) async {
    try {
      final rawEmail = await _getSessionEmail();
      final res = await http.post(
        Uri.parse('$baseUrl/api/staff/dispatcher/dispatch-order'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'request_id': requestId,
          'email': rawEmail,
          'force_short': forceShort,
        }),
      );
      if (!mounted) return;
      final data = jsonDecode(res.body);
      final bool isOk = res.statusCode == 200 && data['success'] == true;
      final bool isShort = data['short_stock'] == true;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: isOk
              ? AppPalette.teal
              : (isShort ? Colors.orange.shade800 : Colors.red),
          content: Text(data['message'] ?? 'Updated!'),
        ),
      );
      _fetchDispatcherData();
    } catch (e) {
      debugPrint('Dispatch order error: $e');
    }
  }

  Widget _buildHeaderBanner() {
    return Container(
      width: double.infinity,
      color: AppPalette.teal,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: SafeArea(
        bottom: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello, Dispatcher · $_cityName',
                    style: const TextStyle(fontSize: 14, color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _staffName,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.white,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$_dispatchedCount',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: AppPalette.white,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'orders dispatched',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatGrid() {
    final totalOrdersCount = _toDispatchCount + _dispatchedCount;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.assignment_outlined,
                count: totalOrdersCount,
                label: 'Total Orders',
                background: AppPalette.mint,
                textColor: AppPalette.teal,
                onTap: () {
                  setState(() {
                    _navIndex = 0;
                    _dispatchFilter = 'pending';
                  });
                },
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _StatCard(
                icon: Icons.hourglass_empty,
                count: _toDispatchCount,
                label: 'To Dispatch',
                background: AppPalette.yellow,
                textColor: AppPalette.orangeText,
                onTap: () {
                  setState(() {
                    _navIndex = 0;
                    _dispatchFilter = 'pending';
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.local_shipping_outlined,
                count: _dispatchedCount,
                label: 'Dispatched',
                background: AppPalette.blue,
                textColor: AppPalette.blueText,
                onTap: () {
                  setState(() {
                    _navIndex = 0;
                    _dispatchFilter = 'dispatched';
                  });
                },
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _StatCard(
                icon: Icons.inventory_2_outlined,
                count: _sortedUnitsTotal,
                label: 'Sorted Units',
                background: AppPalette.green,
                textColor: AppPalette.greenText,
                onTap: () => setState(() => _navIndex = 1),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDispatchTab() {
    final displayed = _filteredOrders;
    final nextOrder = _orders.isNotEmpty ? _orders.first : null;
    final isViewingDispatched = _dispatchFilter == 'dispatched';

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      children: [
        _buildStatGrid(),
        const SizedBox(height: 22),
        InkWell(
          onTap: nextOrder != null
              ? () => _checkAndDispatchOrder(nextOrder['request_id'])
              : _fetchDispatcherData,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              color: AppPalette.teal,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(
                nextOrder != null
                    ? 'Dispatch Next: ${nextOrder['order_code'] ?? nextOrder['ngo_name'] ?? 'Order'}'
                    : 'Refresh Orders',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppPalette.white,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isViewingDispatched
                  ? 'Dispatched NGO Orders'
                  : 'NGO Orders To Dispatch',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppPalette.black,
              ),
            ),
            if (isViewingDispatched)
              TextButton(
                onPressed: () => setState(() => _dispatchFilter = 'pending'),
                child: const Text('Show To Dispatch'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (displayed.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppPalette.white,
              border: Border.all(color: AppPalette.line),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(
              child: Text(
                isViewingDispatched
                    ? 'No dispatched orders yet.'
                    : 'No NGO orders waiting to dispatch.',
                style: const TextStyle(color: AppPalette.grey),
              ),
            ),
          )
        else
          ...displayed.map((o) {
            final status = (o['status'] ?? 'pending').toString();
            final isDispatched = _isAlreadyDispatchedOrDone(status);
            final riderName = (o['rider_name'] ?? '').toString().trim();
            final int availQty =
                int.tryParse(o['available_qty']?.toString() ?? '0') ?? 0;
            final bool isShortStock = o['is_short_stock'] == true;
            final badgeLabel = (!isDispatched && isShortStock)
                ? 'SHORT / N/A'
                : status;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppPalette.white,
                border: Border.all(
                  color: (!isDispatched && isShortStock)
                      ? Colors.orange.shade300
                      : AppPalette.line,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o['medicine_name'] ?? 'Medicine Request',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppPalette.black,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'NGO: ${o['ngo_name'] ?? 'NGO'} · Qty: ${o['quantity'] ?? 0}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppPalette.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusChip(
                        status: badgeLabel,
                        isDispatched: isDispatched,
                        isShortStock: isShortStock,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Stock in Warehouse: $availQty available',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isShortStock
                          ? AppPalette.orangeText
                          : AppPalette.teal,
                    ),
                  ),
                  if (riderName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Assigned Rider: $riderName',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.teal,
                      ),
                    ),
                  ],
                  if (!isDispatched) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _checkAndDispatchOrder(
                              o['request_id'],
                              forceShort: true,
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppPalette.orangeText,
                              side: BorderSide(color: Colors.orange.shade800),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Mark Short / N/A'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () =>
                                _checkAndDispatchOrder(o['request_id']),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppPalette.teal,
                              foregroundColor: AppPalette.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Check & Dispatch'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildSortedStockTab() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      children: [
        const Text(
          'Sorted Warehouse Stock',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppPalette.black,
          ),
        ),
        const SizedBox(height: 12),
        if (_sortedStock.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppPalette.white,
              border: Border.all(color: AppPalette.line),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Center(
              child: Text(
                'No sorted medicines available.',
                style: TextStyle(color: AppPalette.grey),
              ),
            ),
          )
        else
          ..._sortedStock.map((s) {
            final formula = (s['chemical_formula'] ?? '').toString();
            final exp = (s['expiry_date'] ?? '').toString();
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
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
                          s['medicine_name'] ?? 'Medicine',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppPalette.black,
                          ),
                        ),
                        if (formula.isNotEmpty || exp.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (formula.isNotEmpty) 'Formula: $formula',
                              if (exp.isNotEmpty) 'Exp: $exp',
                            ].join(' · '),
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppPalette.grey,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusChip(
                    status: 'Qty: ${s['quantity'] ?? 0}',
                    isDispatched: true,
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_navIndex == 2) {
      return Scaffold(
        body: const StaffProfileScreen(),
        bottomNavigationBar: _buildBottomNav(),
      );
    }

    return Scaffold(
      backgroundColor: AppPalette.white,
      body: Column(
        children: [
          _buildHeaderBanner(),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppPalette.teal),
                  )
                : RefreshIndicator(
                    color: AppPalette.teal,
                    onRefresh: _fetchDispatcherData,
                    child: _navIndex == 0
                        ? _buildDispatchTab()
                        : _buildSortedStockTab(),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        color: AppPalette.white,
        border: Border(top: BorderSide(color: AppPalette.line)),
      ),
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _NavButton(
            icon: Icons.local_shipping_outlined,
            label: 'Dispatch',
            active: _navIndex == 0,
            onTap: () {
              setState(() => _navIndex = 0);
              _fetchDispatcherData();
            },
          ),
          _NavButton(
            icon: Icons.inventory_2_outlined,
            label: 'Sorted',
            active: _navIndex == 1,
            onTap: () {
              setState(() => _navIndex = 1);
              _fetchDispatcherData();
            },
          ),
          _NavButton(
            icon: Icons.person_outline,
            label: 'Profile',
            active: _navIndex == 2,
            onTap: () => setState(() => _navIndex = 2),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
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
        height: 148,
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.status,
    this.isDispatched = false,
    this.isShortStock = false,
  });

  final String status;
  final bool isDispatched;
  final bool isShortStock;

  @override
  Widget build(BuildContext context) {
    Color bgColor = AppPalette.yellow;
    Color txtColor = AppPalette.orangeText;

    if (isDispatched) {
      bgColor = AppPalette.green;
      txtColor = AppPalette.greenText;
    } else if (isShortStock) {
      bgColor = AppPalette.pink;
      txtColor = AppPalette.redText;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: txtColor,
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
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
