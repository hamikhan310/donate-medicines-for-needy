import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../session.dart';
import '../../theme_colors.dart';
import '../../config.dart';

class PickupDetailsScreen extends StatefulWidget {
  const PickupDetailsScreen({super.key});

  @override
  State<PickupDetailsScreen> createState() => _PickupDetailsScreenState();
}

class _PickupDetailsScreenState extends State<PickupDetailsScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  final MapController _mapController = MapController();

  static const Map<String, LatLng> _cityCoords = {
    'karachi': LatLng(24.8607, 67.0011),
    'hyderabad': LatLng(25.3960, 68.3578),
    'sukkur': LatLng(27.7131, 68.8492),
    'quetta': LatLng(30.1798, 66.9750),
    'multan': LatLng(30.1575, 71.5249),
    'faisalabad': LatLng(31.4504, 73.1350),
    'lahore': LatLng(31.5204, 74.3587),
    'rawalpindi': LatLng(33.5651, 73.0169),
    'islamabad': LatLng(33.6844, 73.0479),
    'peshawar': LatLng(34.0151, 71.5249),
  };

  Map<String, dynamic> _pickup = {};
  String _riderEmail = '';
  List<Map<String, dynamic>> _checklist = [];
  bool _isReached = false;
  bool _isDelivered = false;
  bool _isSubmitting = false;
  bool _loaded = false;
  bool _showPhoneNumber = false;

  LatLng _warehousePoint = const LatLng(33.5984, 73.0479);
  LatLng _stopPoint = const LatLng(33.6844, 73.0479);
  String _warehouseLabel = 'Warehouse';
  String _targetAddress = 'City Warehouse';

  @override
  void initState() {
    super.initState();
    _initDetails();
  }

  LatLng _resolveCityFallback(String text, LatLng fallback) {
    final lower = text.toLowerCase();
    for (final entry in _cityCoords.entries) {
      if (lower.contains(entry.key)) {
        return entry.value;
      }
    }
    return fallback;
  }

  bool _checkIsNgoOrder(Map<String, dynamic> taskMap) {
    final type = (taskMap['task_type'] ?? '').toString().trim().toLowerCase();
    if (type == 'ngo_order') return true;
    if (type == 'donation') return false;
    final code = (taskMap['code'] ?? '').toString().trim().toUpperCase();
    if (code.startsWith('#NGO')) return true;
    return taskMap['order_id'] != null && taskMap['donation_id'] == null;
  }

  List<int> _extractIds(
    Map<String, dynamic> taskMap,
    String listKey,
    String singleKey,
  ) {
    final ids = <int>[];
    if (taskMap[listKey] is List) {
      for (final v in (taskMap[listKey] as List)) {
        final parsed = int.tryParse(v?.toString() ?? '0') ?? 0;
        if (parsed > 0 && !ids.contains(parsed)) {
          ids.add(parsed);
        }
      }
    }
    final single = int.tryParse(taskMap[singleKey]?.toString() ?? '0') ?? 0;
    if (single > 0 && !ids.contains(single)) {
      ids.add(single);
    }
    return ids;
  }

  String _partyMatchKey(Map<String, dynamic> taskMap) {
    final int partyId =
        int.tryParse(taskMap['party_id']?.toString() ?? '0') ?? 0;
    if (partyId > 0) {
      return 'id_$partyId';
    }
    final name = (taskMap['donor_name'] ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    final addr = (taskMap['address'] ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    return 'name_${name}__addr_$addr';
  }

  Future<Map<String, dynamic>> _mergeWithPortalSiblings(
    Map<String, dynamic> taskMap,
    String riderEmail,
  ) async {
    final bool isNgo = _checkIsNgoOrder(taskMap);
    final List<int> seedIds = isNgo
        ? _extractIds(taskMap, 'order_ids', 'order_id')
        : _extractIds(taskMap, 'donation_ids', 'donation_id');
    final String seedKey = _partyMatchKey(taskMap);

    try {
      final query = riderEmail.isNotEmpty
          ? '?email=${Uri.encodeComponent(riderEmail)}'
          : '';
      final res = await http.get(Uri.parse('$baseUrl/api/rider/portal$query'));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['success'] == true) {
          final List<dynamic> pool = [
            ...(decoded['pickups'] is List
                ? decoded['pickups'] as List
                : const []),
            ...(decoded['deliveries'] is List
                ? decoded['deliveries'] as List
                : const []),
          ];

          for (final raw in pool) {
            if (raw is! Map) continue;
            final candidate = Map<String, dynamic>.from(raw);
            if (_checkIsNgoOrder(candidate) != isNgo) continue;

            final List<int> candIds = isNgo
                ? _extractIds(candidate, 'order_ids', 'order_id')
                : _extractIds(candidate, 'donation_ids', 'donation_id');

            final bool overlapsId = candIds.any((id) => seedIds.contains(id));
            final bool sameParty =
                seedKey.isNotEmpty && _partyMatchKey(candidate) == seedKey;

            if (overlapsId || sameParty) {
              return <String, dynamic>{
                ...taskMap,
                ...candidate,
                if (isNgo) 'order_ids': candIds else 'donation_ids': candIds,
              };
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Portal sibling sync skipped: $e');
    }

    return taskMap;
  }

  List<Map<String, dynamic>> _buildChecklistItems(
    Map<String, dynamic> taskMap,
    bool reached,
    String formula,
  ) {
    final List<Map<String, dynamic>> result = [];
    final List<dynamic> rawItems = taskMap['items'] is List
        ? List<dynamic>.from(taskMap['items'] as List)
        : <dynamic>[];

    if (rawItems.isNotEmpty) {
      for (int i = 0; i < rawItems.length; i++) {
        final it = rawItems[i];
        final Map<dynamic, dynamic> mapIt = it is Map
            ? it
            : <dynamic, dynamic>{};
        final itemMed = (mapIt['medicine_name'] ?? 'Medicine')
            .toString()
            .trim();
        final itemQty = int.tryParse(mapIt['quantity']?.toString() ?? '') ?? 0;
        final itemUnit = (mapIt['unit'] ?? taskMap['unit'] ?? 'units')
            .toString()
            .trim();
        final itemCode = (mapIt['code'] ?? '').toString().trim();

        final qtyLabel = itemQty > 0
            ? '$itemQty $itemUnit'
            : (rawItems.length == 1
                  ? '${taskMap['quantity'] ?? 1} ${taskMap['unit'] ?? 'units'}'
                  : itemUnit);
        final subParts = <String>[qtyLabel];
        if (itemCode.isNotEmpty && rawItems.length > 1) {
          subParts.add(itemCode);
        }
        if (formula.isNotEmpty) {
          subParts.add(formula);
        }

        result.add(<String, dynamic>{
          'name': itemMed.isNotEmpty ? itemMed : 'Medicine',
          'subtitle': subParts.join(' • '),
          'checked': reached,
        });
      }
      return result;
    }

    final mainMed = (taskMap['medicine_name'] ?? 'Medicine').toString().trim();
    final splitParts = mainMed
        .replaceAllMapped(
          RegExp(r'\s*\+\s*Same-Formula Alt:\s*', caseSensitive: false),
          (_) => ', ',
        )
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    if (splitParts.length > 1) {
      for (int i = 0; i < splitParts.length; i++) {
        final part = splitParts[i];
        final match = RegExp(
          r'\((\d+)\s*units?\)',
          caseSensitive: false,
        ).firstMatch(part);
        final qty = match != null
            ? int.tryParse(match.group(1) ?? '0') ?? 0
            : (i == 0 ? (int.tryParse('${taskMap['quantity'] ?? 1}') ?? 1) : 0);
        final qtyStr = qty > 0
            ? '$qty ${taskMap['unit'] ?? 'units'}'
            : '${taskMap['unit'] ?? 'units'}';
        result.add(<String, dynamic>{
          'name': part,
          'subtitle': '$qtyStr • $formula',
          'checked': reached,
        });
      }
      return result;
    }

    final mainQty = '${taskMap['quantity'] ?? 1} ${taskMap['unit'] ?? 'units'}';
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'name': mainMed.isNotEmpty ? mainMed : 'Medicine',
        'subtitle': '$mainQty • $formula',
        'checked': reached,
      },
    ];
  }

  Future<void> _initDetails() async {
    await UserSession.loadSession();
    final prefs = await SharedPreferences.getInstance();

    final emailFromSession = (UserSession.loggedInEmail ?? '').trim();
    final emailFromPrefs =
        (prefs.getString('email') ??
                prefs.getString('user_email') ??
                prefs.getString('loggedInEmail') ??
                '')
            .trim();
    _riderEmail = emailFromSession.isNotEmpty
        ? emailFromSession
        : emailFromPrefs;

    Map<String, dynamic> taskMap = {};
    final rawJson = prefs.getString('selected_rider_task');
    if (rawJson != null && rawJson.isNotEmpty) {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        taskMap = Map<String, dynamic>.from(decoded);
      }
    }

    taskMap = await _mergeWithPortalSiblings(taskMap, _riderEmail);

    final currentStatus = (taskMap['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();

    final delivered =
        currentStatus == 'delivered' || currentStatus == 'completed';
    final reached =
        delivered ||
        currentStatus == 'collected' ||
        currentStatus == 'picked' ||
        currentStatus == 'picked_up' ||
        currentStatus == 'pickedup';

    final rawWhName =
        (taskMap['warehouse_name'] ??
                taskMap['warehouse_address'] ??
                'City Warehouse')
            .toString()
            .trim();
    final stopAddress = (taskMap['address'] ?? '').toString().trim();

    String formattedWhLabel = rawWhName;
    if (!rawWhName.toLowerCase().startsWith('warehouse')) {
      formattedWhLabel = 'Warehouse $rawWhName';
    }

    final double? parsedWLat = double.tryParse(
      '${taskMap['warehouse_lat'] ?? ''}',
    );
    final double? parsedWLng = double.tryParse(
      '${taskMap['warehouse_lng'] ?? ''}',
    );
    final double? parsedPLat = double.tryParse(
      '${taskMap['pickup_lat'] ?? ''}',
    );
    final double? parsedPLng = double.tryParse(
      '${taskMap['pickup_lng'] ?? ''}',
    );

    final fallbackCoords = _resolveCityFallback(
      '$rawWhName $stopAddress',
      const LatLng(30.1798, 66.9750),
    );

    final LatLng resolvedWarehouse =
        (parsedWLat != null &&
            parsedWLng != null &&
            parsedWLat != 0 &&
            parsedWLng != 0)
        ? LatLng(parsedWLat, parsedWLng)
        : fallbackCoords;

    final LatLng resolvedStop =
        (parsedPLat != null &&
            parsedPLng != null &&
            parsedPLat != 0 &&
            parsedPLng != 0)
        ? LatLng(parsedPLat, parsedPLng)
        : LatLng(
            resolvedWarehouse.latitude + 0.012,
            resolvedWarehouse.longitude + 0.012,
          );

    final bool isNgo = _checkIsNgoOrder(taskMap);

    _warehouseLabel = formattedWhLabel;
    _warehousePoint = resolvedWarehouse;
    _stopPoint = resolvedStop;

    if (isNgo) {
      _targetAddress = reached
          ? (stopAddress.isNotEmpty ? stopAddress : 'NGO Delivery Address')
          : formattedWhLabel;
    } else {
      _targetAddress = reached
          ? formattedWhLabel
          : (stopAddress.isNotEmpty ? stopAddress : 'Donor Pickup Address');
    }

    final formula = (taskMap['formula'] ?? 'Sealed').toString();
    final builtChecklist = _buildChecklistItems(taskMap, reached, formula);

    if (!mounted) return;
    setState(() {
      _pickup = taskMap;
      _isDelivered = delivered;
      _isReached = reached;
      _checklist = builtChecklist;
      _loaded = true;
    });
  }

  Future<void> _updateTaskStatus(String newStatus) async {
    if (newStatus == 'collected' && !_allMedicinesChecked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.orange,
          content: Text(
            'Please check all medicine checkboxes first before marking picked up.',
          ),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final bool isNgo = _checkIsNgoOrder(_pickup);

      final Map<String, dynamic> payload = {
        'task_type': isNgo ? 'ngo_order' : 'donation',
        'status': newStatus,
        'email': _riderEmail,
      };

      if (isNgo) {
        final orderIds = _extractIds(_pickup, 'order_ids', 'order_id');
        if (orderIds.isEmpty) {
          final fallbackId =
              int.tryParse(_pickup['record_id']?.toString() ?? '0') ?? 0;
          if (fallbackId > 0) orderIds.add(fallbackId);
        }
        payload['order_id'] = orderIds.isNotEmpty ? orderIds.first : null;
        payload['order_ids'] = orderIds;
        payload['record_id'] = payload['order_id'];
      } else {
        final donationIds = _extractIds(_pickup, 'donation_ids', 'donation_id');
        if (donationIds.isEmpty) {
          final fallbackId =
              int.tryParse(_pickup['record_id']?.toString() ?? '0') ?? 0;
          if (fallbackId > 0) donationIds.add(fallbackId);
        }
        payload['donation_id'] = donationIds.isNotEmpty
            ? donationIds.first
            : null;
        payload['donation_ids'] = donationIds;
        payload['record_id'] = payload['donation_id'];
      }

      final res = await http.post(
        Uri.parse('$baseUrl/api/rider/update-status'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      final data = jsonDecode(res.body);
      if (!mounted) return;

      if (res.statusCode == 200 && data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        _pickup['status'] = newStatus == 'collected'
            ? 'picked_up'
            : 'delivered';
        _pickup['raw_status'] = _pickup['status'];
        await prefs.setString('selected_rider_task', jsonEncode(_pickup));
        if (!mounted) return;

        setState(() {
          if (newStatus == 'collected') {
            _isReached = true;
            _targetAddress = isNgo
                ? (_pickup['address'] ?? 'NGO Delivery Address').toString()
                : _warehouseLabel;
            _mapController.move(isNgo ? _stopPoint : _warehousePoint, 13.5);
            for (int i = 0; i < _checklist.length; i++) {
              _checklist[i]['checked'] = true;
            }
          } else if (newStatus == 'delivered') {
            _isReached = true;
            _isDelivered = true;
            for (int i = 0; i < _checklist.length; i++) {
              _checklist[i]['checked'] = true;
            }
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppPalette.teal,
            content: Text(newStatus == 'collected' ? 'Picked up' : 'Delivered'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text(
              (data['message'] ?? 'Failed to update status.').toString(),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error updating status: $e')));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showPhoneDialog(String roleLabel, String name, String phone) {
    setState(() => _showPhoneNumber = true);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('$roleLabel Phone Number'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: const TextStyle(
                fontSize: 14,
                color: AppPalette.textGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              phone,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F8278),
              ),
            ),
          ],
        ),
        actions: [
          if (phone != 'N/A' && phone.trim().isNotEmpty)
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: phone));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Phone number copied to clipboard!'),
                  ),
                );
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copy'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  int get _collectedCount =>
      _checklist.where((item) => item['checked'] == true).length;

  bool get _allMedicinesChecked =>
      _checklist.isNotEmpty &&
      _checklist.every((item) => item['checked'] == true);

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppPalette.teal)),
      );
    }

    final bool isNgoOrder = _checkIsNgoOrder(_pickup);
    final code = (_pickup['code'] ?? '#D1').toString();
    final donorName = (_pickup['donor_name'] ?? 'Donor').toString();
    final rawPhone = (_pickup['donor_phone'] ?? '').toString().trim();
    final donorPhone = rawPhone.isEmpty ? 'N/A' : rawPhone;
    final medicineName = (_pickup['medicine_name'] ?? 'Medicine').toString();
    final quantityText =
        '${_pickup['quantity'] ?? 1} ${_pickup['unit'] ?? 'units'}';
    final pickupTime = (_pickup['pickup_time'] ?? 'Today').toString();
    final roleLabel = isNgoOrder ? 'NGO' : 'Donor';

    final LatLng mapCenter = LatLng(
      (_warehousePoint.latitude + _stopPoint.latitude) / 2,
      (_warehousePoint.longitude + _stopPoint.longitude) / 2,
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context, true),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFEDF2F7)),
                      ),
                      child: const Icon(
                        Icons.chevron_left,
                        color: Color(0xFF1F2226),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    isNgoOrder
                        ? 'NGO Delivery Details'
                        : 'Donation Pickup Details',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2226),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FAF8),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Task $code',
                            style: const TextStyle(
                              color: Color(0xFF0F8278),
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _isDelivered
                                ? const Color(0xFFD1FAE5)
                                : _isReached
                                ? const Color(0xFFDBEAFE)
                                : const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _isDelivered
                                ? 'Delivered'
                                : _isReached
                                ? 'Picked Up'
                                : 'Assigned',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _isDelivered
                                  ? const Color(0xFF065F46)
                                  : _isReached
                                  ? const Color(0xFF1E40AF)
                                  : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                roleLabel,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.textGrey,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                donorName,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1F2226),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Phone',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.textGrey,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _showPhoneNumber
                                    ? donorPhone
                                    : 'Tap button below',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1F2226),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Medicine',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.textGrey,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                medicineName,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1F2226),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Quantity',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.textGrey,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$quantityText ($pickupTime)',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1F2226),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEDF2F7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isNgoOrder
                          ? (_isReached
                                ? 'NGO Delivery Location'
                                : 'Warehouse Pickup Location')
                          : (_isReached
                                ? 'Warehouse Drop-off Location'
                                : 'Donor Pickup Location'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.textGrey,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Text('📍 ', style: TextStyle(fontSize: 14)),
                        Expanded(
                          child: Text(
                            _targetAddress,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1F2226),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.warehouse_rounded,
                          size: 15,
                          color: AppPalette.teal,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _warehouseLabel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppPalette.teal,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 210,
                        width: double.infinity,
                        child: FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: mapCenter,
                            initialZoom: 12.5,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName:
                                  'com.example.donate_medicines',
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: _warehousePoint,
                                  width: 140,
                                  height: 64,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppPalette.teal,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          _warehouseLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.warehouse_rounded,
                                        color: AppPalette.teal,
                                        size: 30,
                                      ),
                                    ],
                                  ),
                                ),
                                Marker(
                                  point: _stopPoint,
                                  width: 120,
                                  height: 64,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF2563EB),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          roleLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.location_on,
                                        color: Color(0xFF2563EB),
                                        size: 30,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEDF2F7)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Medicine Checklist',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2226),
                          ),
                        ),
                        Text(
                          '$_collectedCount/${_checklist.length} verified',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F8278),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _checklist.length,
                      itemBuilder: (context, index) {
                        final item = _checklist[index];
                        final checked = item['checked'] == true;
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _checklist[index]['checked'] = !checked;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: checked
                                        ? const Color(0xFF0F8278)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: checked
                                          ? const Color(0xFF0F8278)
                                          : Colors.grey.shade400,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: checked
                                      ? const Icon(
                                          Icons.check,
                                          size: 16,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item['name'].toString(),
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF1F2226),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item['subtitle'].toString(),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppPalette.textGrey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              InkWell(
                onTap: () => _showPhoneDialog(roleLabel, donorName, donorPhone),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.phone_android_rounded,
                        color: Color(0xFF2E7D32),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _showPhoneNumber
                            ? '$roleLabel Phone: $donorPhone'
                            : 'See Phone Number',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (!_isReached)
                InkWell(
                  onTap: _isSubmitting
                      ? null
                      : () => _updateTaskStatus('collected'),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: _allMedicinesChecked
                          ? const Color(0xFF0F8278)
                          : Colors.grey.shade400,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Mark Picked Up',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                )
              else if (!_isDelivered)
                InkWell(
                  onTap: _isSubmitting
                      ? null
                      : () => _updateTaskStatus('delivered'),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Mark Delivered',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDFF5E7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('✅ ', style: TextStyle(fontSize: 16)),
                      Text(
                        'Delivered',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
