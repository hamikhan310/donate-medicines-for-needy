// lib/screens/manager/manager_donations_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../session.dart';
import '../../theme_colors.dart';
import '../../config.dart';

class ManagerDonationsScreen extends StatefulWidget {
  const ManagerDonationsScreen({super.key});

  @override
  State<ManagerDonationsScreen> createState() => _ManagerDonationsScreenState();
}

class _ManagerDonationsScreenState extends State<ManagerDonationsScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  bool _isLoading = true;
  bool _isSubmitting = false;
  List<dynamic> _donations = [];
  List<dynamic> _activeRiders = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      if (UserSession.loggedInEmail == null) {
        await UserSession.loadSession();
      }
      final email = Uri.encodeComponent(UserSession.loggedInEmail ?? '');

      final donRes = await http.get(
        Uri.parse('$baseUrl/api/manager/donations/$email'),
      );
      if (donRes.statusCode == 200) {
        final data = jsonDecode(donRes.body);
        if (data['success'] == true) {
          _donations = data['donations'] ?? [];
        }
      }

      final ridersRes = await http.get(
        Uri.parse('$baseUrl/api/manager/active-riders/$email'),
      );
      if (ridersRes.statusCode == 200) {
        final rData = jsonDecode(ridersRes.body);
        if (rData['success'] == true) {
          _activeRiders = rData['riders'] ?? [];
        }
      }
    } catch (e) {
      debugPrint('Manager donations error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitAction({
    required int donationId,
    required String action,
    int? riderId,
  }) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/manager/donation-action'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'donation_id': donationId,
          'action': action,
          'rider_id': riderId,
          'manager_email': UserSession.loggedInEmail ?? '',
        }),
      );
      final data = jsonDecode(res.body);
      if (!mounted) return;

      if (res.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Updated!'),
            backgroundColor: action == 'approved'
                ? AppPalette.teal
                : Colors.red,
          ),
        );
        await _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Action failed.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('Donation action error: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _openAssignRiderSheet(Map<String, dynamic> donation) {
    if (_activeRiders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.orange,
          content: Text(
            'No active riders available in your city. Activate or approve a rider first.',
          ),
        ),
      );
      return;
    }

    int? selectedRiderId = _activeRiders.first['user_id'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Assign Active Rider — ${donation['medicine_name']}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2226),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pickup: ${donation['pickup_address'] ?? 'Donor Location'}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Select Active City Rider',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F2226),
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _activeRiders.length,
                    itemBuilder: (_, idx) {
                      final rider = _activeRiders[idx];
                      final int uid = rider['user_id'];
                      final bool isSelected = selectedRiderId == uid;

                      return InkWell(
                        onTap: () => setModalState(() => selectedRiderId = uid),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFEAF7F5)
                                : AppPalette.fieldBg,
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
                                color: isSelected
                                    ? AppPalette.teal
                                    : Colors.grey,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      rider['full_name'] ?? 'Rider',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                    Text(
                                      rider['phone'] ?? '',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isSelected)
                                Icon(
                                  Icons.check_circle,
                                  color: AppPalette.teal,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: selectedRiderId == null
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            _submitAction(
                              donationId: donation['donation_id'],
                              action: 'approved',
                              riderId: selectedRiderId,
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Confirm & Assign Pickup',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FA),
      appBar: AppBar(
        title: const Text('Incoming Donations'),
        backgroundColor: AppPalette.teal,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: AppPalette.teal))
          : RefreshIndicator(
              onRefresh: _loadData,
              child: _donations.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            'No donor donations found in your city.',
                            style: TextStyle(color: Colors.grey, fontSize: 15),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _donations.length,
                      itemBuilder: (context, index) {
                        final item = _donations[index];
                        final String status = (item['status'] ?? 'Pending')
                            .toString();
                        final bool isPending =
                            status.trim().toLowerCase() == 'pending';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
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
                                      item['medicine_name'] ?? 'Medicine',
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
                                      color: isPending
                                          ? const Color(0xFFFFF7DF)
                                          : const Color(0xFFEAF7F5),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      status.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: isPending
                                            ? const Color(0xFFD9822B)
                                            : AppPalette.teal,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Donor: ${item['donor_name'] ?? 'Donor'} • Qty: ${item['quantity'] ?? 0}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Condition: ${item['pack_condition'] ?? 'Sealed'} • Exp: ${item['expiry_date'] ?? 'N/A'}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey,
                                ),
                              ),
                              if ((item['pickup_address'] ?? '')
                                  .toString()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Pickup: ${item['pickup_address']}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                              if (item['rider_name'] != null) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.two_wheeler_rounded,
                                      size: 16,
                                      color: AppPalette.teal,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Assigned Rider: ${item['rider_name']}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppPalette.teal,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (isPending) ...[
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () => _submitAction(
                                          donationId: item['donation_id'],
                                          action: 'rejected',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.red,
                                          side: const BorderSide(
                                            color: Colors.red,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                        child: const Text('Reject'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      flex: 2,
                                      child: ElevatedButton(
                                        onPressed: () =>
                                            _openAssignRiderSheet(item),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppPalette.teal,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                        child: const Text(
                                          'Accept & Assign Rider',
                                        ),
                                      ),
                                    ),
                                  ],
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
