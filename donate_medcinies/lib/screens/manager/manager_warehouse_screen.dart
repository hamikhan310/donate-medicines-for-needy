// donate_medcinies/lib/screens/manager/manager_warehouse_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../session.dart';
import '../../theme_colors.dart';
import '../../config.dart';

class ManagerWarehouseScreen extends StatefulWidget {
  final String? managerEmail;

  const ManagerWarehouseScreen({super.key, this.managerEmail});

  @override
  State<ManagerWarehouseScreen> createState() => _ManagerWarehouseScreenState();
}

class _ManagerWarehouseScreenState extends State<ManagerWarehouseScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  bool _isLoading = true;
  bool _showSortedTab = true;
  String _errorMsg = '';

  List<dynamic> _sortedItems = [];
  List<dynamic> _unsortedItems = [];

  @override
  void initState() {
    super.initState();
    _loadWarehouseStock();
  }

  String _cleanDate(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return '';
    final m = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(s);
    if (m != null) return m.group(1)!;
    final dt = DateTime.tryParse(s);
    if (dt != null) {
      final y = dt.year.toString().padLeft(4, '0');
      final mo = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      return '$y-$mo-$d';
    }
    return s;
  }

  Future<void> _loadWarehouseStock() async {
    setState(() {
      _isLoading = true;
      _errorMsg = '';
    });

    try {
      if (UserSession.loggedInEmail == null ||
          UserSession.loggedInEmail!.isEmpty) {
        await UserSession.loadSession();
      }

      final email = (widget.managerEmail ?? UserSession.loggedInEmail ?? '')
          .trim();

      if (email.isEmpty) {
        setState(() {
          _errorMsg = 'Manager email not found in session.';
          _isLoading = false;
        });
        return;
      }

      final uri = Uri.parse(
        '$baseUrl/api/manager/warehouse/${Uri.encodeComponent(email)}',
      );
      final res = await http.get(uri);

      if (res.statusCode != 200) {
        setState(() {
          _errorMsg = 'Failed to load warehouse stock (${res.statusCode}).';
          _isLoading = false;
        });
        return;
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map || decoded['success'] != true) {
        setState(() {
          _errorMsg =
              (decoded is Map ? decoded['message'] : null)?.toString() ??
              'Unable to load warehouse stock.';
          _isLoading = false;
        });
        return;
      }

      final sortedList = List<dynamic>.from(decoded['sorted_items'] ?? []);
      final unsortedList = List<dynamic>.from(decoded['unsorted_items'] ?? []);

      if (sortedList.isEmpty &&
          unsortedList.isEmpty &&
          decoded['items'] is List) {
        for (final entry in (decoded['items'] as List)) {
          if (entry is Map) {
            final st = (entry['status'] ?? '').toString().trim().toLowerCase();
            if (st == 'sorted' || st == 'verified' || st == 'available') {
              sortedList.add(entry);
            } else if (st == 'unsorted') {
              unsortedList.add(entry);
            }
          }
        }
      }

      setState(() {
        _sortedItems = sortedList;
        _unsortedItems = unsortedList;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('ManagerWarehouseScreen error: $e');
      if (mounted) {
        setState(() {
          _errorMsg = 'Error loading warehouse stock: $e';
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildStockCard(dynamic rawItem, {required bool isSorted}) {
    final item = rawItem is Map ? rawItem : <String, dynamic>{};
    final medName = (item['medicine_name'] ?? 'Medicine').toString();
    final qty = item['quantity'] ?? 0;
    final formula = (item['chemical_formula'] ?? item['formula'] ?? '')
        .toString()
        .trim();
    final expiry = _cleanDate(item['expiry_date']);
    final status = (item['status'] ?? (isSorted ? 'Sorted' : 'Unsorted'))
        .toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  medName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2226),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isSorted
                      ? const Color(0xFFEAF7F5)
                      : const Color(0xFFFFF3E6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isSorted ? AppPalette.teal : Colors.orange.shade800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Quantity: $qty',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF3A3F45),
            ),
          ),
          if (formula.isNotEmpty || expiry.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (formula.isNotEmpty) 'Formula: $formula',
                if (expiry.isNotEmpty) 'Expiry: $expiry',
              ].join('  •  '),
              style: const TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeList = _showSortedTab ? _sortedItems : _unsortedItems;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FA),
      appBar: AppBar(
        backgroundColor: AppPalette.teal,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Warehouse Stock',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadWarehouseStock,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _showSortedTab = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: _showSortedTab
                            ? AppPalette.teal
                            : const Color(0xFFF1F3F5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Sorted (${_sortedItems.length})',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _showSortedTab
                              ? Colors.white
                              : const Color(0xFF1F2226),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _showSortedTab = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: !_showSortedTab
                            ? Colors.orange.shade700
                            : const Color(0xFFF1F3F5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Unsorted (${_unsortedItems.length})',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: !_showSortedTab
                              ? Colors.white
                              : const Color(0xFF1F2226),
                        ),
                      ),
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
                : _errorMsg.isNotEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        _errorMsg,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadWarehouseStock,
                    child: activeList.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 140),
                              Center(
                                child: Text(
                                  _showSortedTab
                                      ? 'No sorted medicines ready for dispatch yet.'
                                      : 'No unsorted stock in warehouse.',
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: activeList.length,
                            itemBuilder: (context, index) => _buildStockCard(
                              activeList[index],
                              isSorted: _showSortedTab,
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
