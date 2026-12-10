import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme_colors.dart';
import '../../session.dart';
import 'deliveries_screen.dart';
import 'pickup_details_screen.dart';
import 'rider_profile_screen.dart';
import '../../config.dart';

class RiderDashboard extends StatefulWidget {
  const RiderDashboard({super.key});

  @override
  State<RiderDashboard> createState() => _RiderDashboardState();
}

class _RiderDashboardState extends State<RiderDashboard> {
  final String baseUrl = ApiConfig.baseUrl;
  int _selectedIndex = 0;
  bool isLoading = true;
  String dashboardError = '';

  String riderName = 'Rider';
  String riderEmail = '';

  int todaysTasks = 0;
  int assignedCount = 0;
  int completedCount = 0;
  int deliveredCount = 0;

  List pickups = [];
  List deliveries = [];

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<String> _getRiderEmail() async {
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

  Future<void> _loadDashboard() async {
    setState(() {
      isLoading = true;
      dashboardError = '';
    });
    try {
      final email = await _getRiderEmail();
      riderEmail = email;

      if (email.isEmpty) {
        if (!mounted) return;
        setState(() {
          isLoading = false;
          dashboardError = 'Rider session email is empty. Please login again.';
        });
        return;
      }

      final url = Uri.parse(
        '$baseUrl/api/rider/dashboard?email=${Uri.encodeComponent(email)}',
      );
      final response = await http.get(url);

      if (!mounted) return;
      if (!response.body.trim().startsWith('{')) {
        setState(() {
          isLoading = false;
          dashboardError =
              'Server error (${response.statusCode}): ${response.body}';
        });
        return;
      }

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final r = data['rider'] ?? {};
        final stats = data['stats'] ?? {};
        setState(() {
          riderName = (r['full_name'] ?? 'Rider').toString();
          riderEmail = (r['email'] ?? email).toString();

          todaysTasks = stats['todays_tasks'] ?? 0;
          assignedCount = stats['assigned'] ?? 0;
          completedCount = stats['completed'] ?? 0;
          deliveredCount = stats['delivered'] ?? 0;

          pickups = List.from(data['pickups'] ?? []);
          deliveries = List.from(data['deliveries'] ?? []);
        });
      } else {
        setState(() {
          dashboardError =
              (data['message'] ?? data['error'] ?? 'Failed to load rider tasks')
                  .toString();
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        dashboardError = 'Connection error: $e';
      });
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _openTaskDetails(Map item) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_rider_task', jsonEncode(item));
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PickupDetailsScreen()),
    );
    await _loadDashboard();
  }

  Future<void> _showTaskPopup(Map item) async {
    final bool isDelivered = item['status'] == 'delivered';
    final bool isNgo = (item['task_type'] ?? 'donation') == 'ngo_order';
    final String code = (item['code'] ?? '#DON').toString();
    final String medicineName = (item['medicine_name'] ?? 'Medicine')
        .toString();
    final String partyName = (item['donor_name'] ?? 'Donor').toString();
    final String partyPhone = (item['donor_phone'] ?? 'N/A').toString();
    final String pickupAddress = (item['address'] ?? 'N/A').toString();
    final String warehouseName = (item['warehouse_name'] ?? 'City Warehouse')
        .toString();
    final String warehouseAddress =
        (item['warehouse_address'] ?? item['city'] ?? 'N/A').toString();
    final String statusText =
        (item['raw_status'] ?? item['status'] ?? 'Pending').toString();
    final String qtyText =
        '${item['quantity'] ?? 0} ${item['unit'] ?? 'units'}';
    final String timeText = (item['pickup_time'] ?? 'Today').toString();
    final String createdAt = (item['created_at'] ?? '').toString();
    final String notes = (item['notes'] ?? '').toString();
    final List itemsList = List.from(item['items'] ?? []);

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppPalette.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  '$code · $medicineName',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppPalette.black,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isDelivered ? AppPalette.green : AppPalette.yellow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDelivered
                        ? AppPalette.greenText
                        : AppPalette.orangeText,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PopupInfoRow(label: isNgo ? 'NGO' : 'Donor', value: partyName),
                _PopupInfoRow(label: 'Phone', value: partyPhone),
                _PopupInfoRow(label: 'Quantity', value: qtyText),
                _PopupInfoRow(
                  label: isNgo ? 'Handover Slot' : 'Pickup Date',
                  value: timeText,
                ),
                if (createdAt.isNotEmpty)
                  _PopupInfoRow(label: 'Created', value: createdAt),
                const Divider(height: 18),
                _PopupInfoRow(
                  label: isNgo ? 'NGO Address' : 'Pickup Address',
                  value: pickupAddress,
                ),
                _PopupInfoRow(label: 'Warehouse', value: warehouseName),
                _PopupInfoRow(
                  label: 'Warehouse Address',
                  value: warehouseAddress,
                ),
                if (notes.isNotEmpty) ...[
                  const Divider(height: 18),
                  _PopupInfoRow(label: 'Notes', value: notes),
                ],
                if (itemsList.isNotEmpty) ...[
                  const Divider(height: 18),
                  const Text(
                    'Medicine Items',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final med in itemsList)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppPalette.line),
                        ),
                        child: Text(
                          '${med['medicine_name'] ?? 'Medicine'} — ${med['quantity'] ?? 0} ${med['unit'] ?? 'units'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppPalette.black,
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'Close',
                style: TextStyle(color: AppPalette.grey),
              ),
            ),
            if (!isDelivered)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppPalette.teal,
                  foregroundColor: AppPalette.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _openTaskDetails(item);
                },
                child: const Text('Open Map & Action'),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget currentBody;

    if (_selectedIndex == 0) {
      currentBody = RefreshIndicator(
        color: AppPalette.teal,
        onRefresh: _loadDashboard,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              Container(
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
                            const Text(
                              'Hello, Rider',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              riderName,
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
                            '$deliveredCount',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: AppPalette.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'deliveries done',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _RiderStatCard(
                            icon: Icons.pin_drop_outlined,
                            count: todaysTasks,
                            label: "Today's Tasks",
                            background: AppPalette.mint,
                            textColor: AppPalette.teal,
                            onTap: () => setState(() => _selectedIndex = 1),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _RiderStatCard(
                            icon: Icons.assignment_outlined,
                            count: assignedCount,
                            label: 'Assigned',
                            background: AppPalette.yellow,
                            textColor: AppPalette.orangeText,
                            onTap: () => setState(() => _selectedIndex = 1),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _RiderStatCard(
                            icon: Icons.check_circle_outline,
                            count: completedCount,
                            label: 'Completed',
                            background: AppPalette.green,
                            textColor: AppPalette.greenText,
                            onTap: () => setState(() => _selectedIndex = 2),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _RiderStatCard(
                            icon: Icons.local_shipping_outlined,
                            count: deliveredCount,
                            label: 'Delivered',
                            background: AppPalette.blue,
                            textColor: AppPalette.blueText,
                            onTap: () => setState(() => _selectedIndex = 2),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Assigned Pickups & NGO Tasks',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppPalette.black,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (pickups.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          dashboardError.isNotEmpty
                              ? dashboardError
                              : 'No assigned pickups found yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: dashboardError.isNotEmpty
                                ? Colors.red
                                : AppPalette.grey,
                          ),
                        ),
                      )
                    else
                      for (int i = 0; i < pickups.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _PickupTile(
                            item: Map.from(pickups[i]),
                            onTap: () => _showTaskPopup(Map.from(pickups[i])),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else if (_selectedIndex == 1) {
      currentBody = Column(
        children: [
          Container(
            width: double.infinity,
            color: AppPalette.teal,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: const SafeArea(
              bottom: false,
              child: Text(
                'Assigned Pickups',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppPalette.white,
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppPalette.teal,
              onRefresh: _loadDashboard,
              child: pickups.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 140),
                        Center(
                          child: Text(
                            dashboardError.isNotEmpty
                                ? dashboardError
                                : 'No pickups available.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: dashboardError.isNotEmpty
                                  ? Colors.red
                                  : AppPalette.grey,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(20),
                      itemCount: pickups.length,
                      itemBuilder: (context, index) {
                        final item = Map.from(pickups[index]);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _PickupTile(
                            item: item,
                            onTap: () => _showTaskPopup(item),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      );
    } else if (_selectedIndex == 2) {
      currentBody = DeliveriesScreen(
        deliveries: deliveries,
        onRefresh: _loadDashboard,
      );
    } else {
      currentBody = const RiderProfileScreen();
    }

    return Scaffold(
      backgroundColor: AppPalette.white,
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppPalette.teal),
            )
          : Column(
              children: [
                Expanded(child: currentBody),
                Container(
                  decoration: const BoxDecoration(
                    color: AppPalette.white,
                    border: Border(top: BorderSide(color: AppPalette.line)),
                  ),
                  padding: const EdgeInsets.only(top: 8, bottom: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _RiderNavButton(
                        icon: Icons.home,
                        label: 'Home',
                        active: _selectedIndex == 0,
                        onTap: () => setState(() => _selectedIndex = 0),
                      ),
                      _RiderNavButton(
                        icon: Icons.assignment_outlined,
                        label: 'Pickups',
                        active: _selectedIndex == 1,
                        onTap: () => setState(() => _selectedIndex = 1),
                      ),
                      _RiderNavButton(
                        icon: Icons.inventory_2_outlined,
                        label: 'Delivery',
                        active: _selectedIndex == 2,
                        onTap: () => setState(() => _selectedIndex = 2),
                      ),
                      _RiderNavButton(
                        icon: Icons.person_outline,
                        label: 'Profile',
                        active: _selectedIndex == 3,
                        onTap: () => setState(() => _selectedIndex = 3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _PopupInfoRow extends StatelessWidget {
  const _PopupInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppPalette.grey,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: AppPalette.black),
            ),
          ),
        ],
      ),
    );
  }
}

class _RiderStatCard extends StatelessWidget {
  const _RiderStatCard({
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

class _PickupTile extends StatelessWidget {
  const _PickupTile({required this.item, required this.onTap});

  final Map item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isCollected =
        (item['status'] ?? '').toString().toLowerCase() == 'collected' ||
        (item['status'] ?? '').toString().toLowerCase() == 'picked_up';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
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
                    (item['donor_name'] ?? 'Donor').toString(),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item['code'] ?? '#DON'} · ${item['city'] ?? item['warehouse_name'] ?? ''} · ${item['medicine_name']}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppPalette.grey,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isCollected ? AppPalette.blue : AppPalette.mint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isCollected
                    ? 'Picked Up'
                    : (item['pickup_time'] ?? 'Assigned').toString(),
                style: TextStyle(
                  fontSize: 12,
                  color: isCollected ? AppPalette.blueText : AppPalette.teal,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 18, color: AppPalette.grey),
          ],
        ),
      ),
    );
  }
}

class _RiderNavButton extends StatelessWidget {
  const _RiderNavButton({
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
