// lib/screens/staff/sorter_dashboard.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../session.dart';
import '../../theme_colors.dart';
import '../auth/login_screen.dart';
import 'staff_profile.dart';
import '../../config.dart';

class SorterDashboard extends StatefulWidget {
  const SorterDashboard({super.key});

  @override
  State<SorterDashboard> createState() => _SorterDashboardState();
}

class _SorterDashboardState extends State<SorterDashboard> {
  final String baseUrl = ApiConfig.baseUrl;
  bool _isLoading = true;
  int _navIndex = 0; // 0 = Sort, 1 = Sorted, 2 = Profile
  String _staffName = 'Sorter';
  String _cityName = 'City';
  String _currentEmail = '';
  List<dynamic> _donations = [];
  List<dynamic> _stock = [];

  @override
  void initState() {
    super.initState();
    _fetchSorterData();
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
    final resolved = sessionEmail.isNotEmpty ? sessionEmail : prefsEmail;
    _currentEmail = resolved;
    return resolved;
  }

  String _cleanDateText(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return '';
    final isoMatch = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(s);
    if (isoMatch != null) return isoMatch.group(1)!;
    final parsed = DateTime.tryParse(s);
    if (parsed != null) {
      final y = parsed.year.toString().padLeft(4, '0');
      final m = parsed.month.toString().padLeft(2, '0');
      final d = parsed.day.toString().padLeft(2, '0');
      return '$y-$m-$d';
    }
    return s;
  }

  Future<void> _fetchSorterData() async {
    setState(() => _isLoading = true);
    try {
      final rawEmail = await _getSessionEmail();
      final email = Uri.encodeComponent(rawEmail);
      final res = await http.get(Uri.parse('$baseUrl/api/staff/sorter/$email'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          final rawDonations = List<dynamic>.from(data['donations'] ?? []);
          final activeDonations = rawDonations.where((d) {
            final st = (d['review_status'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
            return st != 'rejected' &&
                st != 'sorted' &&
                st != 'verified' &&
                st != 'available';
          }).toList();

          setState(() {
            _staffName = data['staff_name'] ?? _staffName;
            _cityName = data['city_name'] ?? _cityName;
            _donations = activeDonations;
            _stock = data['sorted_stock'] ?? data['stock'] ?? [];
          });
        }
      }
    } catch (e) {
      debugPrint('Sorter dashboard error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openSortDialog(Map item) async {
    final int receivedQty = int.tryParse('${item['quantity'] ?? 0}') ?? 0;
    final qtyCtrl = TextEditingController(text: '$receivedQty');
    final formulaCtrl = TextEditingController(
      text: (item['chemical_formula'] ?? '').toString(),
    );
    final expiryCtrl = TextEditingController(
      text: _cleanDateText(item['expiry_date']),
    );

    final int shelfMonths =
        int.tryParse('${item['shelf_life_months'] ?? 0}') ?? 0;
    final int maxExtDays =
        int.tryParse('${item['max_extension_days'] ?? 0}') ??
        (shelfMonths * 30);
    final bool canExtend = item['can_extend'] == true || maxExtDays > 0;
    int selectedExtDays = 0;

    final List<int> dayOptions = [0];
    if (canExtend && maxExtDays > 0) {
      final step = maxExtDays <= 15 ? 1 : (maxExtDays / 5).ceil();
      for (int d = step; d < maxExtDays; d += step) {
        dayOptions.add(d);
      }
      if (!dayOptions.contains(maxExtDays)) {
        dayOptions.add(maxExtDays);
      }
      dayOptions.sort();
    }

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final parsedQty = int.tryParse(qtyCtrl.text.trim()) ?? receivedQty;
          final damagedCount = receivedQty - parsedQty;

          return AlertDialog(
            title: Text(
              'Verify & Sort — ${item['medicine_name'] ?? 'Medicine'}',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: canExtend
                          ? const Color(0xFFEAF7F5)
                          : const Color(0xFFFDECEC),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      canExtend
                          ? 'DB Shelf Life: $shelfMonths mo -> up to +$maxExtDays days extension.'
                          : 'DB Rule: Not extendable past expiry date (0 days allowed).',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: canExtend
                            ? AppPalette.teal
                            : Colors.red.shade700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Usable / Sorted Qty (Received: $receivedQty)',
                      helperText: damagedCount > 0
                          ? 'Damaged / reduced: $damagedCount units'
                          : 'Enter lower number if any units are damaged',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: formulaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Chemical Formula (e.g. C8H9NO2)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: expiryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Base Expiry Date (YYYY-MM-DD)',
                      hintText: '2026-11-30',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Select Extension Days (from shelf life):',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    initialValue: selectedExtDays,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: dayOptions
                        .map(
                          (d) => DropdownMenuItem<int>(
                            value: d,
                            child: Text(
                              d == 0
                                  ? '0 days (No extension)'
                                  : '+$d days extension',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: canExtend
                        ? (val) {
                            setDialogState(() {
                              selectedExtDays = val ?? 0;
                            });
                          }
                        : null,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _markSorted(
                    item,
                    'Rejected',
                    receivedQty,
                    formulaCtrl.text.trim(),
                    _cleanDateText(expiryCtrl.text.trim()),
                    0,
                  );
                },
                child: const Text(
                  'Reject',
                  style: TextStyle(color: Colors.red),
                ),
              ),
              ElevatedButton(
                onPressed: () {
                  final nextQty = int.tryParse(qtyCtrl.text.trim());
                  if (nextQty == null || nextQty <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        backgroundColor: Colors.red,
                        content: Text(
                          'Enter a valid quantity greater than 0, or click Reject.',
                        ),
                      ),
                    );
                    return;
                  }
                  if (receivedQty > 0 && nextQty > receivedQty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: Colors.red,
                        content: Text(
                          'Sorted quantity ($nextQty) cannot exceed received quantity ($receivedQty).',
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(ctx);
                  _markSorted(
                    item,
                    'Sorted',
                    nextQty,
                    formulaCtrl.text.trim(),
                    _cleanDateText(expiryCtrl.text.trim()),
                    selectedExtDays,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppPalette.teal,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Mark Sorted'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _markSorted(
    Map item,
    String status,
    int sortedQuantity,
    String chemicalFormula,
    String expiryDate,
    int extensionDays,
  ) async {
    try {
      final email = _currentEmail.isNotEmpty
          ? _currentEmail
          : await _getSessionEmail();
      final res = await http.post(
        Uri.parse('$baseUrl/api/staff/sorter/mark-sorted'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'donation_id': item['donation_id'],
          'item_id': item['item_id'],
          'inventory_id': item['inventory_id'],
          'medicine_name': item['medicine_name'],
          'quantity': sortedQuantity,
          'chemical_formula': chemicalFormula,
          'expiry_date': expiryDate,
          'extension_days': extensionDays,
          'status': status,
          'email': email,
        }),
      );
      if (!mounted) return;
      final data = jsonDecode(res.body);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: res.statusCode == 200 && data['success'] == true
              ? AppPalette.teal
              : Colors.red,
          content: Text(data['message'] ?? 'Updated!'),
        ),
      );
      if (res.statusCode == 200 && data['success'] == true) {
        _fetchSorterData();
      }
    } catch (e) {
      debugPrint('Mark sorted error: $e');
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
    final int toSortCount = _donations.length;
    final int sortedCount = _stock.length;
    final int totalCount = toSortCount + sortedCount;

    return Row(
      children: [
        Expanded(
          child: _SummaryCard(
            label: 'Total',
            value: '$totalCount',
            color: const Color(0xFF1F2226),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryCard(
            label: 'To Sort',
            value: '$toSortCount',
            color: Colors.orange.shade800,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryCard(
            label: 'Sorted Total',
            value: '$sortedCount',
            color: AppPalette.teal,
          ),
        ),
      ],
    );
  }

  Widget _buildSortTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSummaryStrip(),
        const SizedBox(height: 18),
        const Text(
          'Items To Sort',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2226),
          ),
        ),
        const SizedBox(height: 12),
        if (_donations.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No rider-delivered items available to sort.'),
            ),
          )
        else
          ..._donations.map((d) {
            final code = (d['code'] ?? '#DON-${d['donation_id']}').toString();
            final status = (d['review_status'] ?? 'Delivered').toString();
            final expStr = _cleanDateText(d['expiry_date']);
            final int shelfMonths =
                int.tryParse('${d['shelf_life_months'] ?? 0}') ?? 0;
            final int maxDays =
                int.tryParse('${d['max_extension_days'] ?? 0}') ??
                (shelfMonths * 30);
            final bool canExt = d['can_extend'] == true || maxDays > 0;
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${d['medicine_name'] ?? 'Medicine'} ($code)',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        status.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppPalette.teal,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Qty: ${d['quantity']} • Pack: ${d['pack_condition']}${expStr.isNotEmpty ? ' • Exp: $expStr' : ''}',
                    style: const TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    canExt
                        ? 'Shelf life: $shelfMonths mo (up to +$maxDays days extension)'
                        : 'Extension not allowed',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: canExt ? AppPalette.teal : Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _openSortDialog(Map.from(d)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppPalette.teal,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Check Expiry & Mark Sorted'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildSortedTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSummaryStrip(),
        const SizedBox(height: 18),
        const Text(
          'Sorted Medicines',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2226),
          ),
        ),
        const SizedBox(height: 12),
        if (_stock.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No sorted medicines yet.'),
            ),
          )
        else
          ..._stock.map((s) {
            final formula = (s['chemical_formula'] ?? '').toString();
            final exp = _cleanDateText(s['expiry_date']);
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
                      'Sorter - $_cityName',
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
                    onRefresh: _fetchSorterData,
                    child: _navIndex == 0 ? _buildSortTab() : _buildSortedTab(),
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
          _fetchSorterData();
        }
      },
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.fact_check_outlined),
          label: 'Sort',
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
