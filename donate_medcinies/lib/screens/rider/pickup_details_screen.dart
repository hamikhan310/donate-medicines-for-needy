// lib/screens/rider/pickup_details_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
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

  Map _pickup = {};
  String _riderEmail = '';
  List _checklist = [];
  bool _isReached = false;
  bool _isDelivered = false;
  bool _isSubmitting = false;
  bool _loaded = false;

  LatLng _targetPoint = const LatLng(33.5984, 73.0479);
  String _targetAddress = 'City Warehouse';

  @override
  void initState() {
    super.initState();
    _initDetails();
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

    Map taskMap = {};
    final rawJson = prefs.getString('selected_rider_task');
    if (rawJson != null && rawJson.isNotEmpty) {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        taskMap = Map.from(decoded);
      }
    }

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

    final double wLat =
        double.tryParse('${taskMap['warehouse_lat'] ?? 33.5984}') ?? 33.5984;
    final double wLng =
        double.tryParse('${taskMap['warehouse_lng'] ?? 73.0479}') ?? 73.0479;
    final double pLat =
        double.tryParse('${taskMap['pickup_lat'] ?? 33.6844}') ?? 33.6844;
    final double pLng =
        double.tryParse('${taskMap['pickup_lng'] ?? 73.0479}') ?? 73.0479;

    final bool isNgo =
        (taskMap['task_type'] ?? 'donation').toString() == 'ngo_order';

    if (isNgo) {
      _targetPoint = reached ? LatLng(pLat, pLng) : LatLng(wLat, wLng);
      _targetAddress = reached
          ? (taskMap['address'] ?? 'NGO Delivery Address').toString()
          : (taskMap['warehouse_address'] ??
                    taskMap['warehouse_name'] ??
                    'City Warehouse')
                .toString();
    } else {
      _targetPoint = LatLng(wLat, wLng);
      _targetAddress = (taskMap['warehouse_address'] ?? 'City Warehouse')
          .toString();
    }

    final mainMed = (taskMap['medicine_name'] ?? 'Medicine').toString();
    final mainQty = '${taskMap['quantity'] ?? 1} ${taskMap['unit'] ?? 'packs'}';
    final formula = (taskMap['formula'] ?? 'Sealed').toString();

    if (!mounted) return;
    setState(() {
      _pickup = taskMap;
      _isDelivered = delivered;
      _isReached = reached;
      _checklist = [
        {
          'name': mainMed,
          'subtitle': '$mainQty • $formula',
          'checked': reached,
        },
      ];
      _loaded = true;
    });
  }

  Future<void> _updateTaskStatus(String newStatus) async {
    setState(() => _isSubmitting = true);
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/rider/update-status'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'record_id': _pickup['record_id'] ?? _pickup['donation_id'],
          'donation_id': _pickup['donation_id'],
          'order_id': _pickup['order_id'] ?? _pickup['donation_id'],
          'task_type': _pickup['task_type'] ?? 'donation',
          'status': newStatus,
          'email': _riderEmail,
        }),
      );

      final data = jsonDecode(res.body);
      if (!mounted) return;

      if (res.statusCode == 200 && data['success'] == true) {
        setState(() {
          if (newStatus == 'collected') {
            _isReached = true;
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
            content: Text(data['message'] ?? 'Status updated!'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text(data['message'] ?? 'Failed to update status.'),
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

  int get _collectedCount =>
      _checklist.where((item) => item['checked'] == true).length;

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppPalette.teal)),
      );
    }

    final bool isNgoOrder =
        (_pickup['task_type'] ?? 'donation').toString() == 'ngo_order';
    final code = (_pickup['code'] ?? '#DON-1').toString();
    final donorName = (_pickup['donor_name'] ?? 'Donor').toString();
    final donorPhone = (_pickup['donor_phone'] ?? 'N/A').toString();
    final medicineName = (_pickup['medicine_name'] ?? 'Medicine').toString();
    final quantityText =
        '${_pickup['quantity'] ?? 1} ${_pickup['unit'] ?? 'packs'}';
    final pickupTime = (_pickup['pickup_time'] ?? 'Today').toString();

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
                    onTap: () => Navigator.pop(context),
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
                        ? 'NGO Order Pickup & Delivery'
                        : 'Warehouse Drop-off',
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
                        Text(
                          'Task $code',
                          style: const TextStyle(
                            color: Color(0xFF0F8278),
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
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
                                isNgoOrder ? 'NGO' : 'Donor',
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
                                donorPhone,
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
                          : 'Warehouse Location',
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
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 190,
                        width: double.infinity,
                        child: FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: _targetPoint,
                            initialZoom: 13.5,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png?lang=en',
                              userAgentPackageName:
                                  'com.example.donate_medicines',
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: _targetPoint,
                                  width: 40,
                                  height: 40,
                                  child: Icon(
                                    Icons.location_on,
                                    color: _isDelivered
                                        ? Colors.green
                                        : AppPalette.teal,
                                    size: 36,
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
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Calling $donorPhone...')),
                  );
                },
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
                        Icons.phone_in_talk,
                        color: Color(0xFF2E7D32),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isNgoOrder ? 'Call NGO' : 'Call Donor',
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
                      color: const Color(0xFF0F8278),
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
                          : Text(
                              isNgoOrder
                                  ? 'Mark Delivered to NGO'
                                  : 'Give to Sorter (Warehouse)',
                              style: const TextStyle(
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
                  child: Column(
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('✅ ', style: TextStyle(fontSize: 16)),
                          Text(
                            'Completed!',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isNgoOrder
                            ? 'Delivered to NGO successfully.'
                            : 'Given to warehouse (added to Unsorted stock for Sorter).',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF166534),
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
