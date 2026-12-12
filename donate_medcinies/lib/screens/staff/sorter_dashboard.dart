// lib/screens/staff/sorter_dashboard.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../session.dart';
import '../../theme_colors.dart';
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
  String _sortFilter = 'all'; // 'all', 'extendable', 'standard'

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

  bool _canExtendItem(Map item) {
    final int shelfMonths =
        int.tryParse('${item['shelf_life_months'] ?? 0}') ?? 0;
    final int maxDays =
        int.tryParse('${item['max_extension_days'] ?? 0}') ??
        (shelfMonths * 30);
    return item['can_extend'] == true || maxDays > 0;
  }

  int get _sortedUnitsTotal {
    int total = 0;
    for (final s in _stock) {
      total += int.tryParse('${s['quantity'] ?? 0}') ?? 0;
    }
    return total;
  }

  List<dynamic> get _filteredDonations {
    if (_sortFilter == 'extendable') {
      return _donations.where((d) => _canExtendItem(Map.from(d))).toList();
    }
    if (_sortFilter == 'standard') {
      return _donations.where((d) => !_canExtendItem(Map.from(d))).toList();
    }
    return _donations;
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
                    'Hello, Sorter · $_cityName',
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
                  '$_sortedUnitsTotal',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: AppPalette.white,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'sorted units',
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
    final int toSortCount = _donations.length;
    final int sortedCount = _stock.length;
    final int totalCount = toSortCount + sortedCount;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.inventory_2_outlined,
                count: totalCount,
                label: 'Total Items',
                background: AppPalette.mint,
                textColor: AppPalette.teal,
                onTap: () {
                  setState(() {
                    _navIndex = 0;
                    _sortFilter = 'all';
                  });
                },
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _StatCard(
                icon: Icons.hourglass_empty,
                count: toSortCount,
                label: 'To Sort',
                background: AppPalette.yellow,
                textColor: AppPalette.orangeText,
                onTap: () {
                  setState(() {
                    _navIndex = 0;
                    _sortFilter = 'all';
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
                icon: Icons.fact_check_outlined,
                count: sortedCount,
                label: 'Sorted Total',
                background: AppPalette.blue,
                textColor: AppPalette.blueText,
                onTap: () => setState(() => _navIndex = 1),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _StatCard(
                icon: Icons.check_circle_outline,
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

  Widget _buildSortTab() {
    final displayed = _filteredDonations;
    final nextItem = displayed.isNotEmpty ? displayed.first : null;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      children: [
        _buildStatGrid(),
        const SizedBox(height: 22),
        InkWell(
          onTap: nextItem != null
              ? () => _openSortDialog(Map.from(nextItem))
              : _fetchSorterData,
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
                nextItem != null
                    ? 'Verify Next: ${nextItem['medicine_name'] ?? 'Medicine'}'
                    : 'Refresh Queue',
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
            const Text(
              'Items To Sort',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppPalette.black,
              ),
            ),
            if (_sortFilter != 'all')
              TextButton(
                onPressed: () => setState(() => _sortFilter = 'all'),
                child: const Text('Show All'),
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
            child: const Center(
              child: Text(
                'No rider-delivered items available to sort.',
                style: TextStyle(color: AppPalette.grey),
              ),
            ),
          )
        else
          ...displayed.map((d) {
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppPalette.white,
                border: Border.all(color: AppPalette.line),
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
                              '${d['medicine_name'] ?? 'Medicine'} ($code)',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppPalette.black,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Qty: ${d['quantity']} · Pack: ${d['pack_condition']}${expStr.isNotEmpty ? ' · Exp: $expStr' : ''}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppPalette.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusChip(status: status),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    canExt
                        ? 'Shelf life: $shelfMonths mo (up to +$maxDays days extension)'
                        : 'Extension not allowed',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: canExt ? AppPalette.teal : AppPalette.grey,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _openSortDialog(Map.from(d)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.teal,
                        foregroundColor: AppPalette.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Check Expiry & Mark Sorted'),
                    ),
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
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      children: [
        const Text(
          'Sorted Medicines',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppPalette.black,
          ),
        ),
        const SizedBox(height: 12),
        if (_stock.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppPalette.white,
              border: Border.all(color: AppPalette.line),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Center(
              child: Text(
                'No sorted medicines yet.',
                style: TextStyle(color: AppPalette.grey),
              ),
            ),
          )
        else
          ..._stock.map((s) {
            final formula = (s['chemical_formula'] ?? '').toString();
            final exp = _cleanDateText(s['expiry_date']);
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
                    forcedGreen: true,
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
            icon: Icons.fact_check_outlined,
            label: 'Sort',
            active: _navIndex == 0,
            onTap: () {
              setState(() => _navIndex = 0);
              _fetchSorterData();
            },
          ),
          _NavButton(
            icon: Icons.inventory_2_outlined,
            label: 'Sorted',
            active: _navIndex == 1,
            onTap: () {
              setState(() => _navIndex = 1);
              _fetchSorterData();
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
  const _StatusChip({required this.status, this.forcedGreen = false});
  final String status;
  final bool forcedGreen;

  @override
  Widget build(BuildContext context) {
    final lower = status.trim().toLowerCase();
    Color bgColor = AppPalette.yellow;
    Color txtColor = AppPalette.orangeText;

    if (forcedGreen ||
        ['completed', 'delivered', 'sorted', 'verified'].contains(lower)) {
      bgColor = AppPalette.green;
      txtColor = AppPalette.greenText;
    } else if (['rejected', 'cancelled', 'declined'].contains(lower)) {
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
