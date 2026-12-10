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
  List<dynamic> _orders = [];
  List<dynamic> _riders = [];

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

  bool _isVisibleInManagerOrders(dynamic order) {
    final st = (order['status'] ?? 'pending').toString().trim().toLowerCase();
    return st == 'pending' ||
        st == 'stock_verified' ||
        st == 'van_prepared' ||
        st == 'en_route';
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final rawEmail = await _getEmail();
      final email = Uri.encodeComponent(rawEmail);

      final res = await http.get(Uri.parse('$baseUrl/api/manager/orders/$email'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          final List<dynamic> raw = data['orders'] ?? [];
          _orders = raw.where(_isVisibleInManagerOrders).toList();
        }
      }

      final ridersRes = await http.get(
        Uri.parse('$baseUrl/api/manager/active-riders/$email'),
      );
      if (ridersRes.statusCode == 200) {
        final rData = jsonDecode(ridersRes.body);
        if (rData['success'] == true) {
          _riders = List<dynamic>.from(rData['riders'] ?? []);
        }
      }
    } catch (e) {
      debugPrint('Orders error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _updateOrderStatus(int requestId, String status) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/manager/order-action'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'request_id': requestId, 'status': status}),
      );
      final data = jsonDecode(res.body);
      if (!mounted) return;
      if (res.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Updated!'),
            backgroundColor: status == 'rejected'
                ? Colors.red
                : (status == 'transfer'
                      ? Colors.orange.shade800
                      : AppPalette.teal),
          ),
        );
        _fetchData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Failed to update order'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('Order action error: $e');
    }
  }

  Future<void> _assignRider(int requestId, int riderId) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/manager/assign-rider'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'order_id': requestId,
          'request_id': requestId,
          'rider_id': riderId,
        }),
      );
      final data = jsonDecode(res.body);
      if (!mounted) return;
      if (res.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Rider assigned!'),
            backgroundColor: AppPalette.teal,
          ),
        );
        _fetchData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Failed to assign rider'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('Assign rider error: $e');
    }
  }

  void _openRiderPicker(dynamic order) {
    final int reqId = int.tryParse(order['request_id']?.toString() ?? '0') ?? 0;
    final String medName = (order['medicine_name'] ?? 'Medicine').toString();
    final String address = (order['delivery_address'] ?? '').toString();

    if (_riders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No free active riders available right now.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    int? selectedRiderId = int.tryParse(
      _riders[0]['user_id']?.toString() ?? '0',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Assign Active Rider — $medName',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2226),
                    ),
                  ),
                  if (address.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Delivery: $address',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Select Active City Rider',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1F2226),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ..._riders.map((r) {
                    final int rId =
                        int.tryParse(r['user_id']?.toString() ?? '0') ?? 0;
                    final String rName = (r['full_name'] ?? 'Rider').toString();
                    final String rPhone = (r['phone'] ?? '').toString();
                    final bool isSelected = selectedRiderId == rId;

                    return InkWell(
                      onTap: () {
                        setModalState(() => selectedRiderId = rId);
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFEAF7F5)
                              : const Color(0xFFF3F5F7),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppPalette.teal
                                : Colors.transparent,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.two_wheeler_rounded,
                              color: isSelected ? AppPalette.teal : Colors.grey,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rName,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1F2226),
                                    ),
                                  ),
                                  if (rPhone.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      rPhone,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                Icons.check_circle_rounded,
                                color: AppPalette.teal,
                                size: 22,
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (selectedRiderId != null && selectedRiderId! > 0) {
                          Navigator.pop(ctx);
                          _assignRider(reqId, selectedRiderId!);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Confirm & Assign Delivery',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FA),
      appBar: AppBar(
        title: const Text('NGO Orders'),
        backgroundColor: AppPalette.teal,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: AppPalette.teal))
          : RefreshIndicator(
              onRefresh: _fetchData,
              child: _orders.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            'No NGO orders found.',
                            style: TextStyle(color: Colors.grey, fontSize: 15),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _orders.length,
                      itemBuilder: (context, index) {
                        final order = _orders[index];
                        final int reqId =
                            int.tryParse(
                              order['request_id']?.toString() ?? '0',
                            ) ??
                            0;
                        final String status = (order['status'] ?? 'pending')
                            .toString();
                        final String statusLower = status.trim().toLowerCase();
                        final bool isPending = statusLower == 'pending';
                        final bool isVanPrepared =
                            statusLower == 'van_prepared';
                        final bool isShortStock =
                            isPending && order['is_short_stock'] == true;
                        final bool returnedByDispatcher =
                            isPending &&
                            order['returned_by_dispatcher'] == true;
                        final int availQty =
                            int.tryParse(
                              order['available_qty']?.toString() ?? '0',
                            ) ??
                            0;
                        final String? nearestWhName =
                            order['nearest_warehouse_name']?.toString();
                        final String riderName = (order['rider_name'] ?? '')
                            .toString()
                            .trim();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: isShortStock
                                ? Border.all(
                                    color: Colors.orange.shade300,
                                    width: 1.2,
                                  )
                                : null,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      order['ngo_name'] ?? 'NGO',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1F2226),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isShortStock
                                        ? 'SHORT STOCK'
                                        : status.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isShortStock
                                          ? Colors.orange.shade900
                                          : AppPalette.teal,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${order['medicine_name']} • Quantity: ${order['quantity']}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Warehouse Stock: $availQty available'
                                '${returnedByDispatcher ? ' • Returned by Dispatcher (Not Available)' : ''}'
                                '${isShortStock && nearestWhName != null ? ' • Nearest: $nearestWhName' : ''}',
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
                              if ((order['ngo_phone'] ?? '')
                                  .toString()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Contact: ${order['ngo_phone']}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                              if (isPending) ...[
                                const SizedBox(height: 14),
                                if (isShortStock) ...[
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton(
                                      onPressed: () =>
                                          _updateOrderStatus(reqId, 'transfer'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.orange.shade800,
                                        foregroundColor: Colors.white,
                                      ),
                                      child: Text(
                                        nearestWhName != null
                                            ? 'Transfer to Nearest ($nearestWhName)'
                                            : 'Transfer to Nearest Warehouse',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: () => _updateOrderStatus(
                                          reqId,
                                          'rejected',
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red,
                                          foregroundColor: Colors.white,
                                        ),
                                        child: const Text('Reject'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: () => _updateOrderStatus(
                                          reqId,
                                          'approved',
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppPalette.teal,
                                          foregroundColor: Colors.white,
                                        ),
                                        child: const Text('Approve'),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else if (isVanPrepared) ...[
                                const SizedBox(height: 14),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: () => _openRiderPicker(order),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppPalette.teal,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const Text('Assign Rider'),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
