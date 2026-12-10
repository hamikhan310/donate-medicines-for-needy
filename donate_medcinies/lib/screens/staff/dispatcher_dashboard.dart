// lib/screens/staff/dispatcher_dashboard.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../session.dart';
import '../../theme_colors.dart';
import '../auth/login_screen.dart';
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
  List<dynamic> _sortedStock = [];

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

  Future<void> _fetchDispatcherData() async {
    setState(() => _isLoading = true);
    try {
      final rawEmail = await _getSessionEmail();
      final email = Uri.encodeComponent(rawEmail);
      final res = await http.get(Uri.parse('$baseUrl/api/staff/dispatcher/$email'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          setState(() {
            _staffName = data['staff_name'] ?? _staffName;
            _cityName = data['city_name'] ?? _cityName;
            _orders = List<dynamic>.from(data['orders'] ?? []);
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

  bool _isAlreadyDispatchedOrDone(String status) {
    final s = status.trim().toLowerCase();
    return s == 'van_prepared' ||
        s == 'en_route' ||
        s == 'delivered' ||
        s.contains('dispatch') ||
        s.contains('transit') ||
        s.contains('deliver') ||
        s.contains('collect') ||
        s.contains('complet');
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

  Future<void> _logout() async {
    await UserSession.clearSession();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Widget _buildSummaryStrip() {
    final int totalOrders = _orders.length;
    final int dispatchedCount = _orders.where((o) {
      final st = (o['status'] ?? '').toString();
      return _isAlreadyDispatchedOrDone(st);
    }).length;
    final int toDispatchCount = (totalOrders - dispatchedCount).clamp(
      0,
      totalOrders,
    );

    return Row(
      children: [
        Expanded(
          child: _SummaryCard(
            label: 'Total',
            value: '$totalOrders',
            color: const Color(0xFF1F2226),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryCard(
            label: 'To Dispatch',
            value: '$toDispatchCount',
            color: Colors.orange.shade800,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryCard(
            label: 'Dispatched Total',
            value: '$dispatchedCount',
            color: AppPalette.teal,
          ),
        ),
      ],
    );
  }

  Widget _buildDispatchTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSummaryStrip(),
        const SizedBox(height: 18),
        const Text(
          'NGO Orders To Dispatch',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2226),
          ),
        ),
        const SizedBox(height: 12),
        if (_orders.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No NGO orders available.'),
            ),
          )
        else
          ..._orders.map((o) {
            final status = (o['status'] ?? 'pending').toString();
            final isDispatched = _isAlreadyDispatchedOrDone(status);
            final riderName = (o['rider_name'] ?? '').toString().trim();
            final int availQty =
                int.tryParse(o['available_qty']?.toString() ?? '0') ?? 0;
            final bool isShortStock = o['is_short_stock'] == true;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: (!isDispatched && isShortStock)
                    ? Border.all(color: Colors.orange.shade300, width: 1.2)
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          o['medicine_name'] ?? 'Medicine Request',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        (!isDispatched && isShortStock)
                            ? 'SHORT / UNAVAILABLE'
                            : status.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDispatched
                              ? AppPalette.teal
                              : Colors.orange.shade800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'NGO: ${o['ngo_name'] ?? 'NGO'} • Qty: ${o['quantity'] ?? 0}',
                    style: const TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Stock in Warehouse: $availQty available',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isShortStock
                          ? Colors.orange.shade900
                          : AppPalette.teal,
                    ),
                  ),
                  if (riderName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Assigned Rider: $riderName',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.teal,
                      ),
                    ),
                  ],
                  if (!isDispatched) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _checkAndDispatchOrder(
                              o['request_id'],
                              forceShort: true,
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.orange.shade900,
                              side: BorderSide(color: Colors.orange.shade800),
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
                              foregroundColor: Colors.white,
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
      padding: const EdgeInsets.all(16),
      children: [
        _buildSummaryStrip(),
        const SizedBox(height: 18),
        const Text(
          'Sorted Warehouse Stock',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2226),
          ),
        ),
        const SizedBox(height: 12),
        if (_sortedStock.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No sorted medicines available.'),
            ),
          )
        else
          ..._sortedStock.map((s) {
            final formula = (s['chemical_formula'] ?? '').toString();
            final exp = (s['expiry_date'] ?? '').toString();
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s['medicine_name'] ?? 'Medicine',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (formula.isNotEmpty || exp.isNotEmpty)
                          Text(
                            [
                              if (formula.isNotEmpty) 'Formula: $formula',
                              if (exp.isNotEmpty) 'Exp: $exp',
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    'Qty: ${s['quantity'] ?? 0}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppPalette.teal,
                    ),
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
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dispatcher - $_cityName',
                      style: const TextStyle(
                        color: Color(0xFFD1EAE4),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _staffName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout_rounded, color: Colors.white),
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
    return BottomNavigationBar(
      currentIndex: _navIndex,
      selectedItemColor: AppPalette.teal,
      unselectedItemColor: Colors.grey,
      onTap: (idx) {
        setState(() => _navIndex = idx);
        if (idx != 2) {
          _fetchDispatcherData();
        }
      },
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.local_shipping_outlined),
          label: 'Dispatch',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.inventory_2_outlined),
          label: 'Sorted',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.person_outline),
          label: 'Profile',
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
