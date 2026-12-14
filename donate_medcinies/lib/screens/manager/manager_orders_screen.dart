// lib/screens/manager/manager_orders_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../session.dart';
import '../../theme_colors.dart';
import '../../config.dart';

class ManagerOrdersScreen extends StatefulWidget {
  const ManagerOrdersScreen({super.key});

  @override
  State<ManagerOrdersScreen> createState() => _ManagerOrdersScreenState();
}

class _ManagerOrdersScreenState extends State<ManagerOrdersScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  List<dynamic> _pendingOrders = [];
  List<dynamic> _activeRiders = [];
  final Map<int, int> _selectedRiderByOrder = {};
  final Map<int, int> _selectedWarehouseByOrder = {};

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<String> _getEmail() async {
    await UserSession.loadSession();
    final prefs = await SharedPreferences.getInstance();
    final sessionEmail = (UserSession.loggedInEmail ?? '').trim();
    if (sessionEmail.isNotEmpty) {
      return sessionEmail;
    }
    return (prefs.getString('email') ??
            prefs.getString('user_email') ??
            prefs.getString('loggedInEmail') ??
            '')
        .trim();
  }

  Future<void> _fetchRiders(String encodedEmail) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/manager/active-riders/$encodedEmail'),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true && mounted) {
          final riders = List<dynamic>.from(data['riders'] ?? []);
          final activeIds = riders
              .map((r) => int.tryParse(r['user_id']?.toString() ?? '0') ?? 0)
              .where((id) => id > 0)
              .toSet();
          setState(() {
            _activeRiders = riders;
            _selectedRiderByOrder.removeWhere(
              (_, rId) => !activeIds.contains(rId),
            );
          });
        }
      }
    } catch (e) {
      debugPrint('Riders error: $e');
    }
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final rawEmail = await _getEmail();
      if (rawEmail.isEmpty) {
        if (mounted) {
          setState(() {
            _errorMessage = 'Manager email not found in session.';
            _isLoading = false;
          });
        }
        return;
      }

      final email = Uri.encodeComponent(rawEmail);
      await _fetchRiders(email);

      final res = await http.get(
        Uri.parse('$baseUrl/api/manager/orders/$email?only_pending=true'),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          final List<dynamic> raw = List<dynamic>.from(data['orders'] ?? []);
          final filtered = raw.where((o) {
            final st = (o['status'] ?? 'pending')
                .toString()
                .trim()
                .toLowerCase();
            final hasRider =
                o['rider_id'] != null &&
                o['rider_id'].toString().trim().isNotEmpty &&
                o['rider_id'].toString().trim() != '0';
            final readyForRider =
                (o['ready_for_rider'] == true) ||
                (st == 'van_prepared' && !hasRider);
            return st == 'pending' || readyForRider;
          }).toList();

          if (mounted) {
            setState(() {
              _pendingOrders = filtered;
              for (final o in filtered) {
                final reqId =
                    int.tryParse(o['request_id']?.toString() ?? '0') ?? 0;
                if (reqId > 0 &&
                    !_selectedRiderByOrder.containsKey(reqId) &&
                    _activeRiders.isNotEmpty) {
                  final firstId =
                      int.tryParse(
                        _activeRiders.first['user_id']?.toString() ?? '0',
                      ) ??
                      0;
                  if (firstId > 0) {
                    _selectedRiderByOrder[reqId] = firstId;
                  }
                }
              }
            });
          }
        } else if (mounted) {
          setState(() {
            _errorMessage = (data['message'] ?? 'Unable to load NGO orders.')
                .toString();
          });
        }
      } else if (mounted) {
        setState(() {
          _errorMessage = 'Server error (${res.statusCode}) loading orders.';
        });
      }
    } catch (e) {
      debugPrint('Orders error: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Connection error: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _ngoGroupKey(Map<String, dynamic> o) {
    final int ngoId = int.tryParse(o['ngo_user_id']?.toString() ?? '0') ?? 0;
    if (ngoId > 0) {
      return 'id_$ngoId';
    }
    final name = (o['ngo_name'] ?? 'ngo')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    final addr = (o['delivery_address'] ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    return 'name_${name}__addr_$addr';
  }

  List<Map<String, dynamic>> _buildDisplayOrders() {
    final List<Map<String, dynamic>> result = [];
    final Map<String, int> readyGroupIndex = {};

    for (final raw in _pendingOrders) {
      final order = Map<String, dynamic>.from(raw as Map);
      final String st = (order['status'] ?? 'pending')
          .toString()
          .trim()
          .toLowerCase();
      final bool hasRider =
          order['rider_id'] != null &&
          order['rider_id'].toString().trim().isNotEmpty &&
          order['rider_id'].toString().trim() != '0';
      final bool readyForRider =
          (order['ready_for_rider'] == true) ||
          (st == 'van_prepared' && !hasRider);
      final int reqId =
          int.tryParse(order['request_id']?.toString() ?? '0') ?? 0;
      final int reqQty =
          int.tryParse(order['quantity']?.toString() ?? '0') ?? 0;

      if (!readyForRider) {
        order['grouped_request_ids'] = reqId > 0 ? <int>[reqId] : <int>[];
        order['grouped_orders'] = <Map<String, dynamic>>[order];
        result.add(order);
        continue;
      }

      final key = _ngoGroupKey(order);
      if (!readyGroupIndex.containsKey(key)) {
        readyGroupIndex[key] = result.length;
        result.add(<String, dynamic>{
          ...order,
          'ready_for_rider': true,
          'grouped_request_ids': reqId > 0 ? <int>[reqId] : <int>[],
          'grouped_orders': <Map<String, dynamic>>[order],
          'quantity': reqQty,
        });
      } else {
        final target = result[readyGroupIndex[key]!];
        final List<int> ids = List<int>.from(
          target['grouped_request_ids'] ?? [],
        );
        if (reqId > 0 && !ids.contains(reqId)) {
          ids.add(reqId);
        }
        target['grouped_request_ids'] = ids;

        final List<Map<String, dynamic>> groupedOrders =
            List<Map<String, dynamic>>.from(target['grouped_orders'] ?? []);
        groupedOrders.add(order);
        target['grouped_orders'] = groupedOrders;

        target['quantity'] =
            (int.tryParse(target['quantity']?.toString() ?? '0') ?? 0) + reqQty;

        final existingCode = (target['order_code'] ?? '').toString();
        final newCode = (order['order_code'] ?? '#$reqId').toString();
        if (!existingCode.contains(newCode)) {
          target['order_code'] = '$existingCode, $newCode';
        }

        final existingMed = (target['medicine_name'] ?? '').toString();
        final newMed = (order['medicine_name'] ?? 'Medicine').toString();
        if (!existingMed.toLowerCase().contains(newMed.toLowerCase())) {
          target['medicine_name'] = '$existingMed, $newMed';
        }
      }
    }

    return result;
  }

  Future<void> _confirmAndAcceptOrder({
    required int reqId,
    required String requestedMed,
    required bool usesSameFormulaAlt,
    required String formula,
    required List<dynamic> alternatives,
  }) async {
    if (!usesSameFormulaAlt) {
      await _updateOrderStatus(reqId, 'approved');
      return;
    }

    final altSummary = alternatives
        .map((a) => '${a['medicine_name']} (${a['usable_qty']} units)')
        .join(', ');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Use Same-Formula Alternative?'),
        content: Text(
          '$requestedMed is short in stock, but same-formula medicine${formula.isNotEmpty ? ' ($formula)' : ''} is available:\n\n$altSummary\n\nDo you want to approve this order using the same-formula medicine?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppPalette.teal,
              foregroundColor: Colors.white,
            ),
            child: const Text('Approve with Alternative'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _updateOrderStatus(reqId, 'approved');
    }
  }

  Future<void> _updateOrderStatus(
    int requestId,
    String status, {
    List<int>? requestIds,
    int? riderId,
    int? toWarehouseId,
  }) async {
    if (_isSubmitting) return;

    if (status == 'assign' && (riderId == null || riderId <= 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an active rider first.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final Map<String, dynamic> payload = {
        'request_id': requestId,
        'status': status,
      };
      if (requestIds != null && requestIds.isNotEmpty) {
        payload['request_ids'] = requestIds;
      }
      if (riderId != null && riderId > 0) {
        payload['rider_id'] = riderId;
      }
      if (toWarehouseId != null && toWarehouseId > 0) {
        payload['to_warehouse_id'] = toWarehouseId;
      }

      final res = await http.post(
        Uri.parse('$baseUrl/api/manager/order-action'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      final data = jsonDecode(res.body);
      if (!mounted) return;

      if (res.statusCode == 200 && data['success'] == true) {
        final isRejectAction =
            status == 'not_available' ||
            status == 'cancel' ||
            status == 'cancelled' ||
            status == 'reject' ||
            status == 'rejected';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((data['message'] ?? 'Updated!').toString()),
            backgroundColor: isRejectAction
                ? Colors.red
                : (status == 'transfer' || status == 'pass_order'
                      ? Colors.orange.shade800
                      : AppPalette.teal),
          ),
        );
        await _fetchData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              (data['message'] ?? 'Failed to update order').toString(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('Order action error: $e');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    final int reqId = int.tryParse(order['request_id']?.toString() ?? '0') ?? 0;
    final int reqQty = int.tryParse(order['quantity']?.toString() ?? '0') ?? 0;
    final int exactStock =
        int.tryParse(order['exact_available_qty']?.toString() ?? '0') ?? 0;
    final int altStock =
        int.tryParse(order['alt_available_qty']?.toString() ?? '0') ?? 0;
    final int usableStock =
        int.tryParse(
          (order['total_stock'] ?? order['available_qty'] ?? 0).toString(),
        ) ??
        0;
    final int nonUsableQty =
        int.tryParse(order['non_usable_qty']?.toString() ?? '0') ?? 0;
    final String formula = (order['chemical_formula'] ?? '').toString().trim();
    final List<dynamic> alternatives = order['alternative_medicines'] is List
        ? List<dynamic>.from(order['alternative_medicines'])
        : [];
    final bool usesSameFormulaAlt =
        (order['uses_same_formula_alt'] == true) ||
        (exactStock < reqQty && usableStock >= reqQty && altStock > 0);
    final int? subMedId = int.tryParse(
      order['substitute_medicine_id']?.toString() ?? '',
    );
    final String? subMedName = order['substitute_medicine_name']?.toString();

    final String rawStatus = (order['status'] ?? 'pending')
        .toString()
        .trim()
        .toLowerCase();
    final bool readyForRider =
        (order['ready_for_rider'] == true) || rawStatus == 'van_prepared';
    final List<int> readyIdsForNgo = List<int>.from(
      order['grouped_request_ids'] ?? (reqId > 0 ? [reqId] : <int>[]),
    );
    final List<Map<String, dynamic>> groupedOrders =
        List<Map<String, dynamic>>.from(order['grouped_orders'] ?? [order]);
    final bool isCombined = readyForRider && groupedOrders.length > 1;

    final bool canAccept = usableStock >= reqQty;
    final bool isShortStock = !readyForRider && !canAccept;
    final String? nextWhName = order['next_warehouse_name']?.toString();

    final List<dynamic> availableWarehouses =
        order['available_warehouses'] is List
        ? List<dynamic>.from(order['available_warehouses'])
        : [];

    int? selectedWhId = _selectedWarehouseByOrder[reqId];
    final validWhIds = availableWarehouses
        .map((w) => int.tryParse(w['warehouse_id']?.toString() ?? '0') ?? 0)
        .where((id) => id > 0)
        .toSet();
    if (selectedWhId == null || !validWhIds.contains(selectedWhId)) {
      selectedWhId = validWhIds.isNotEmpty ? validWhIds.first : null;
    }

    String selectedWhCityName = (nextWhName ?? 'Warehouse').toString();
    for (final w in availableWarehouses) {
      final wId = int.tryParse(w['warehouse_id']?.toString() ?? '0') ?? 0;
      if (wId == selectedWhId) {
        selectedWhCityName = (w['city_name'] ?? selectedWhCityName).toString();
        break;
      }
    }

    int? selectedRiderId = _selectedRiderByOrder[reqId];
    final validRiderIds = _activeRiders
        .map((r) => int.tryParse(r['user_id']?.toString() ?? '0') ?? 0)
        .where((id) => id > 0)
        .toSet();
    if (selectedRiderId == null || !validRiderIds.contains(selectedRiderId)) {
      selectedRiderId = validRiderIds.isNotEmpty ? validRiderIds.first : null;
    }

    final String badgeText = readyForRider
        ? (isCombined
              ? 'READY (${groupedOrders.length} ORDERS)'
              : 'READY FOR RIDER')
        : (usesSameFormulaAlt
              ? 'SAME FORMULA ALT'
              : (canAccept ? 'STOCK READY' : 'SHORT STOCK'));

    final Color badgeBg = readyForRider
        ? const Color(0xFFE0F2F1)
        : (usesSameFormulaAlt
              ? const Color(0xFFE3F2FD)
              : (isShortStock
                    ? const Color(0xFFFFF3E0)
                    : const Color(0xFFEAF7F5)));

    final Color badgeFg = readyForRider
        ? AppPalette.teal
        : (usesSameFormulaAlt
              ? Colors.blue.shade800
              : (isShortStock ? Colors.orange.shade900 : AppPalette.teal));

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: readyForRider
              ? AppPalette.teal
              : (isShortStock
                    ? Colors.orange.shade300
                    : AppPalette.teal.withValues(alpha: 0.25)),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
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
                  (order['ngo_name'] ?? 'NGO').toString(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2226),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Order ${order['order_code'] ?? '#$reqId'}',
            style: const TextStyle(fontSize: 12.5, color: Colors.grey),
          ),
          const Divider(height: 22),
          Text(
            'Medicine: ${order['medicine_name'] ?? 'Medicine'}',
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1F2226),
            ),
          ),
          if (formula.isNotEmpty && !isCombined) ...[
            const SizedBox(height: 4),
            Text(
              'Formula: $formula',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Colors.blueGrey.shade700,
              ),
            ),
          ],
          if ((subMedId != null ||
                  (subMedName != null && subMedName.isNotEmpty)) &&
              !isCombined) ...[
            const SizedBox(height: 4),
            Text(
              'Substitute Medicine: ${subMedName ?? 'ID #$subMedId'}${subMedId != null ? ' (ID: $subMedId)' : ''}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.blue.shade800,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${isCombined ? 'Combined' : 'Requested'} Quantity: $reqQty units',
            style: const TextStyle(fontSize: 14, color: Colors.black87),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: readyForRider || canAccept
                  ? const Color(0xFFEAF7F5)
                  : const Color(0xFFFFF7DF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  readyForRider
                      ? (isCombined
                            ? 'Dispatcher packed ${groupedOrders.length} orders from this NGO — assign 1 rider to deliver all:'
                            : 'Dispatcher packed order — assign a rider to deliver.')
                      : 'Total Usable Stock: $usableStock units',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: readyForRider || canAccept
                        ? AppPalette.teal
                        : const Color(0xFFB45309),
                  ),
                ),
                if (isCombined) ...[
                  const SizedBox(height: 8),
                  ...groupedOrders.map((sub) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${sub['order_code'] ?? '#${sub['request_id']}'}: ${sub['medicine_name'] ?? 'Medicine'} (${sub['quantity'] ?? 0} units)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1F2226),
                        ),
                      ),
                    );
                  }),
                ],
                if (!readyForRider && alternatives.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Exact Stock: $exactStock units • Same-Formula Alt: +$altStock units',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.blue.shade800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Available Alternatives: ${alternatives.map((a) => '${a['medicine_name']} (${a['usable_qty']})').join(', ')}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.black87,
                    ),
                  ),
                ],
                if (!readyForRider && nonUsableQty > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Non-Usable (<3 days to expiry): $nonUsableQty units',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.red.shade700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if ((order['delivery_address'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Delivery: ${order['delivery_address']}',
              style: const TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
          ],
          if ((order['ngo_phone'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Contact: ${order['ngo_phone']}',
              style: const TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
          ],
          const SizedBox(height: 18),
          if (readyForRider) ...[
            if (_activeRiders.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'No active riders available in your city right now.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else ...[
              DropdownButtonFormField<int>(
                initialValue: selectedRiderId,
                decoration: InputDecoration(
                  labelText: 'Select Active Rider',
                  filled: true,
                  fillColor: AppPalette.fieldBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: _activeRiders.map<DropdownMenuItem<int>>((r) {
                  final int rId =
                      int.tryParse(r['user_id']?.toString() ?? '0') ?? 0;
                  final String rName = (r['full_name'] ?? 'Rider').toString();
                  final String rPhone = (r['phone'] ?? '').toString();
                  return DropdownMenuItem<int>(
                    value: rId,
                    child: Text(rPhone.isNotEmpty ? '$rName ($rPhone)' : rName),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedRiderByOrder[reqId] = val);
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: (_isSubmitting || _activeRiders.isEmpty)
                    ? null
                    : () => _updateOrderStatus(
                        reqId,
                        'assign',
                        requestIds: readyIdsForNgo,
                        riderId: selectedRiderId,
                      ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppPalette.teal,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                child: Text(
                  readyIdsForNgo.length > 1
                      ? 'Assign 1 Rider to All ${readyIdsForNgo.length} Orders'
                      : 'Assign Rider',
                ),
              ),
            ),
          ] else ...[
            if (isShortStock && availableWarehouses.isNotEmpty) ...[
              DropdownButtonFormField<int>(
                initialValue: selectedWhId,
                decoration: InputDecoration(
                  labelText: 'Select Target Warehouse',
                  filled: true,
                  fillColor: AppPalette.fieldBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: availableWarehouses.map<DropdownMenuItem<int>>((w) {
                  final int wId =
                      int.tryParse(w['warehouse_id']?.toString() ?? '0') ?? 0;
                  final String cName = (w['city_name'] ?? 'Warehouse')
                      .toString();
                  final int stock =
                      int.tryParse(w['avail']?.toString() ?? '0') ?? 0;
                  return DropdownMenuItem<int>(
                    value: wId,
                    child: Text('$cName (Stock: $stock units)'),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedWarehouseByOrder[reqId] = val);
                  }
                },
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => _updateOrderStatus(
                          reqId,
                          'pass_order',
                          toWarehouseId: selectedWhId,
                        ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade800,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: Text('Transfer to $selectedWhCityName'),
                ),
              ),
              const SizedBox(height: 10),
            ] else if (isShortStock && nextWhName != null) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => _updateOrderStatus(reqId, 'pass_order'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade800,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: Text('Transfer to $nextWhName'),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => _updateOrderStatus(reqId, 'rejected'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: (!canAccept || _isSubmitting)
                        ? null
                        : () => _confirmAndAcceptOrder(
                            reqId: reqId,
                            requestedMed: (order['medicine_name'] ?? 'Medicine')
                                .toString(),
                            usesSameFormulaAlt: usesSameFormulaAlt,
                            formula: formula,
                            alternatives: alternatives,
                          ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayOrders = _buildDisplayOrders();
    final bool hasOrders = displayOrders.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FA),
      appBar: AppBar(
        title: Text(
          hasOrders ? 'NGO Requests (${displayOrders.length})' : 'NGO Requests',
        ),
        backgroundColor: AppPalette.teal,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: AppPalette.teal))
          : RefreshIndicator(
              onRefresh: _fetchData,
              child: !hasOrders
                  ? ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Text(
                            _errorMessage ??
                                'No pending NGO medicine requests for your warehouse.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _errorMessage != null
                                  ? Colors.red
                                  : Colors.grey,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: displayOrders.length,
                      itemBuilder: (context, index) =>
                          _buildOrderCard(displayOrders[index]),
                    ),
            ),
    );
  }
}
