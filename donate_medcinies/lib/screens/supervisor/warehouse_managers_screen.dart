// lib/screens/supervisor/warehouse_managers_screen.dart

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../theme_colors.dart';
import '../../config.dart';

class _WarehouseManagerItem {
  final int cityId;
  final String cityName;
  final String province;
  final int? managerId;
  final String managerName;
  final String managerEmail;
  final String managerPhone;
  final bool isActive;
  final int pendingCount;
  final int totalUnits;
  final int ridersCount;

  _WarehouseManagerItem({
    required this.cityId,
    required this.cityName,
    required this.province,
    this.managerId,
    required this.managerName,
    required this.managerEmail,
    required this.managerPhone,
    required this.isActive,
    required this.pendingCount,
    required this.totalUnits,
    required this.ridersCount,
  });

  factory _WarehouseManagerItem.fromJson(Map<String, dynamic> json) {
    return _WarehouseManagerItem(
      cityId: json['city_id'] ?? 0,
      cityName: json['city_name'] ?? '',
      province: json['province'] ?? 'Pakistan',
      managerId: json['manager_id'],
      managerName: json['manager_name'] ?? 'Not Assigned',
      managerEmail: json['manager_email'] ?? '',
      managerPhone: json['manager_phone'] ?? '',
      isActive: json['is_active'] ?? false,
      pendingCount: json['pending_count'] ?? 0,
      totalUnits: json['total_units'] ?? 0,
      ridersCount: json['riders_count'] ?? 0,
    );
  }
}

class WarehouseManagersScreen extends StatefulWidget {
  const WarehouseManagersScreen({super.key});

  @override
  State<WarehouseManagersScreen> createState() =>
      _WarehouseManagersScreenState();
}

class _WarehouseManagersScreenState extends State<WarehouseManagersScreen> {
  final String baseUrl = ApiConfig.baseUrl;

  bool isLoading = true;
  bool isActionLoading = false;
  int totalCities = 0;
  int coveredCities = 0;
  List<_WarehouseManagerItem> managersList = [];

  @override
  void initState() {
    super.initState();
    fetchWarehouseManagers();
  }

  Future<void> fetchWarehouseManagers() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/supervisor/warehouse-managers'),
      );
      final data = jsonDecode(response.body);

      if (!mounted) return;
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          totalCities = data['total_cities'] ?? 0;
          coveredCities = data['covered_cities'] ?? 0;
          managersList = (data['managers'] as List)
              .map((item) => _WarehouseManagerItem.fromJson(item))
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

  Future<void> _confirmAndFireManager(_WarehouseManagerItem item) async {
    if (item.managerId == null || isActionLoading) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Fire Warehouse Manager'),
        content: Text(
          'Remove ${item.managerName} as the Warehouse Manager of ${item.cityName}? '
          'Their account access will be revoked and ${item.cityName} will become vacant.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppPalette.grey),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppPalette.redText,
              foregroundColor: AppPalette.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Fire Manager'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => isActionLoading = true);
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/supervisor/fire-manager'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'manager_id': item.managerId,
          'city_id': item.cityId,
        }),
      );
      final data = jsonDecode(response.body);
      setState(() => isActionLoading = false);

      if (!mounted) return;
      if (response.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppPalette.teal,
            content: Text(
              data['message'] ?? 'Manager removed from ${item.cityName}.',
            ),
          ),
        );
        fetchWarehouseManagers();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text(data['error'] ?? 'Failed to remove manager.'),
          ),
        );
      }
    } catch (e) {
      setState(() => isActionLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Connection error: $e')));
      }
    }
  }

  void _showManagerDetails(_WarehouseManagerItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${item.cityName} Warehouse',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: item.isActive
                          ? AppPalette.green
                          : AppPalette.yellow,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      item.isActive ? 'Active' : 'Vacant',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: item.isActive
                            ? AppPalette.greenText
                            : AppPalette.orangeText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _detailLine('Manager Name', item.managerName),
              if (item.isActive) ...[
                _detailLine(
                  'Email',
                  item.managerEmail.isNotEmpty ? item.managerEmail : 'N/A',
                ),
                _detailLine(
                  'Phone',
                  item.managerPhone.isNotEmpty ? item.managerPhone : 'N/A',
                ),
              ],
              _detailLine('Pending Pickups', '${item.pendingCount}'),
              _detailLine('Total Units', formatNumber(item.totalUnits)),
              _detailLine('Active Riders', '${item.ridersCount}'),
              const SizedBox(height: 16),
              if (item.isActive)
                InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmAndFireManager(item);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                      color: AppPalette.pink,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.person_remove_outlined,
                          color: AppPalette.redText,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Fire Manager',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppPalette.redText,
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
    );
  }

  Widget _detailLine(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppPalette.grey, fontSize: 14),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              val,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: AppPalette.black,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String formatNumber(int number) {
    final str = number.toString();
    if (str.length <= 3) return str;
    final result = StringBuffer();
    int count = 0;
    for (int i = str.length - 1; i >= 0; i--) {
      result.write(str[i]);
      count++;
      if (count == 3 && i != 0) {
        result.write(',');
        count = 0;
      }
    }
    return result.toString().split('').reversed.join();
  }

  Widget buildManagerCard(_WarehouseManagerItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppPalette.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.cityName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.black,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.province,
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
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: item.isActive ? AppPalette.green : AppPalette.yellow,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    item.isActive ? 'Active' : 'Vacant',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: item.isActive
                          ? AppPalette.greenText
                          : AppPalette.orangeText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppPalette.fieldBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Warehouse Manager',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppPalette.grey,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.managerName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppPalette.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (item.isActive)
                    InkWell(
                      onTap: () => _confirmAndFireManager(item),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.pink,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.person_remove_outlined,
                              size: 15,
                              color: AppPalette.redText,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Fire',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: AppPalette.redText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${item.pendingCount} pending - ${formatNumber(item.totalUnits)} units - ${item.ridersCount} riders',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppPalette.grey,
                  ),
                ),
                InkWell(
                  onTap: () => _showManagerDetails(item),
                  child: const Row(
                    children: [
                      Text(
                        'View details',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppPalette.teal,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right,
                        size: 16,
                        color: AppPalette.teal,
                      ),
                    ],
                  ),
                ),
              ],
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
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppPalette.fieldBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.chevron_left,
                        color: AppPalette.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Text(
                    'Warehouse Managers',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'One manager per city',
                    style: TextStyle(fontSize: 14, color: AppPalette.grey),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.green,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$coveredCities of $totalCities cities covered',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.greenText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppPalette.teal,
                onRefresh: fetchWarehouseManagers,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: isLoading
                      ? const Padding(
                          padding: EdgeInsets.only(top: 60),
                          child: Center(
                            child: Text(
                              'Loading managers...',
                              style: TextStyle(
                                fontSize: 15,
                                color: AppPalette.grey,
                              ),
                            ),
                          ),
                        )
                      : Column(
                          children: [
                            if (managersList.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 40),
                                child: Text(
                                  'No cities found.',
                                  style: TextStyle(color: AppPalette.grey),
                                ),
                              )
                            else
                              for (final item in managersList)
                                buildManagerCard(item),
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
