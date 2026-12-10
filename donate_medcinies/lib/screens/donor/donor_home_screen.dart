// lib/screens/donor/donor_home_screen.dart

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../session.dart';
import '../../theme_colors.dart';
import 'donate_medicine.dart';
import 'history.dart';
import 'profile.dart';
import 'track_donations.dart';
import '../../config.dart';


class _Donation {
  _Donation({
    required this.donationId,
    required this.id,
    required this.medicine,
    required this.quantity,
    required this.unit,
    required this.status,
    required this.category,
  });

  final int donationId;
  final String id;
  final String medicine;
  final int quantity;
  final String unit;
  String status;
  final String category;

  factory _Donation.fromJson(Map<String, dynamic> json) {
    return _Donation(
      donationId: json['donation_id'] ?? 0,
      id: json['id'] ?? '#D000',
      medicine: json['medicine'] ?? '',
      quantity: json['quantity'] ?? 0,
      unit: json['unit'] ?? 'units',
      status: json['status'] ?? 'Pending',
      category: json['category'] ?? 'pending',
    );
  }
}

class DonorHomeScreen extends StatefulWidget {
  const DonorHomeScreen({super.key});

  @override
  State<DonorHomeScreen> createState() => _DonorHomeScreenState();
}

class _DonorHomeScreenState extends State<DonorHomeScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  bool isLoading = true;
  String donorName = 'Loading...';
  int donatedTotal = 0;
  int totalDonations = 0;
  int pendingCount = 0;
  int pickupsCount = 0;
  int completedCount = 0;
  int rejectedCount = 0;

  String selectedFilter = 'all'; // 'all' | 'pending' | 'pickups' | 'completed'
  List<_Donation> myDonations = [];

  @override
  void initState() {
    super.initState();
    fetchDonorData();
  }

  Future<void> fetchDonorData() async {
    try {
      if (UserSession.loggedInEmail == null ||
          UserSession.loggedInEmail!.isEmpty) {
        await UserSession.loadSession();
      }
      final email = UserSession.loggedInEmail ?? '';
      final url = Uri.parse(
        '$baseUrl/api/donor-home?email=${Uri.encodeComponent(email)}',
      );
      final response = await http.get(url);

      if (!mounted) return;
      if (response.statusCode == 200 && response.body.trim().startsWith('{')) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          setState(() {
            donorName = data['donor_name'] ?? 'Donor';
            donatedTotal = data['total_donated'] ?? 0;
            totalDonations = data['counts']['total'] ?? 0;
            pendingCount = data['counts']['pending'] ?? 0;
            pickupsCount = data['counts']['pickups'] ?? 0;
            completedCount = data['counts']['completed'] ?? 0;
            rejectedCount = data['counts']['rejected'] ?? 0;
            myDonations = (data['donations'] as List)
                .map((item) => _Donation.fromJson(item))
                .toList();
            isLoading = false;
          });
          return;
        }
      }
      setState(() {
        donorName = 'Donor';
        isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          donorName = 'Donor';
          isLoading = false;
        });
      }
    }
  }

  List<_Donation> get filteredDonations {
    if (selectedFilter == 'all') return myDonations;
    return myDonations.where((d) => d.category == selectedFilter).toList();
  }

  String get sectionTitle {
    switch (selectedFilter) {
      case 'pending':
        return 'Pending Donations ($pendingCount)';
      case 'pickups':
        return 'Scheduled Pickups ($pickupsCount)';
      case 'completed':
        return 'Completed Donations ($completedCount)';
      default:
        return 'My Donations';
    }
  }

  void _onNavTap(BuildContext context, int index) {
    if (index == 1) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DonateMedicineScreen()),
      ).then((_) => fetchDonorData());
    } else if (index == 2) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DonorHistoryScreen()),
      ).then((_) => fetchDonorData());
    } else if (index == 3) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProfileScreen()),
      ).then((_) => fetchDonorData());
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleList = filteredDonations;

    return Scaffold(
      backgroundColor: AppPalette.white,
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppPalette.teal),
            )
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    color: AppPalette.teal,
                    onRefresh: fetchDonorData,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Hello, Donor',
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: Colors.white70,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          donorName,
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
                                        '$donatedTotal',
                                        style: const TextStyle(
                                          fontSize: 26,
                                          fontWeight: FontWeight.bold,
                                          color: AppPalette.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'medicines donated',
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
                                      child: _StatCard(
                                        icon: Icons.medication,
                                        count: totalDonations,
                                        label: 'Total Donations',
                                        background: AppPalette.mint,
                                        textColor: AppPalette.teal,
                                        isSelected: selectedFilter == 'all',
                                        onTap: () => setState(
                                          () => selectedFilter = 'all',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: _StatCard(
                                        icon: Icons.hourglass_empty,
                                        count: pendingCount,
                                        label: 'Pending',
                                        background: AppPalette.yellow,
                                        textColor: AppPalette.orangeText,
                                        isSelected: selectedFilter == 'pending',
                                        onTap: () => setState(
                                          () => selectedFilter =
                                              selectedFilter == 'pending'
                                              ? 'all'
                                              : 'pending',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _StatCard(
                                        icon: Icons.motorcycle,
                                        count: pickupsCount,
                                        label: 'Pickups',
                                        background: AppPalette.blue,
                                        textColor: AppPalette.blueText,
                                        isSelected: selectedFilter == 'pickups',
                                        onTap: () => setState(
                                          () => selectedFilter =
                                              selectedFilter == 'pickups'
                                              ? 'all'
                                              : 'pickups',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: _StatCard(
                                        icon: Icons.check_circle_outline,
                                        count: completedCount,
                                        label: 'Completed',
                                        background: AppPalette.green,
                                        textColor: AppPalette.greenText,
                                        isSelected:
                                            selectedFilter == 'completed',
                                        onTap: () => setState(
                                          () => selectedFilter =
                                              selectedFilter == 'completed'
                                              ? 'all'
                                              : 'completed',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 22),
                                InkWell(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const DonateMedicineScreen(),
                                    ),
                                  ).then((_) => fetchDonorData()),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    width: double.infinity,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      color: AppPalette.teal,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Center(
                                      child: Text(
                                        '+  Donate Medicine',
                                        style: TextStyle(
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
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      sectionTitle,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: AppPalette.black,
                                      ),
                                    ),
                                    if (selectedFilter != 'all')
                                      InkWell(
                                        onTap: () => setState(
                                          () => selectedFilter = 'all',
                                        ),
                                        child: const Text(
                                          'Show All',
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
                                if (visibleList.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 20,
                                    ),
                                    child: Text(
                                      selectedFilter == 'all'
                                          ? 'No donations found yet.'
                                          : 'No $selectedFilter donations found.',
                                      style: const TextStyle(
                                        color: AppPalette.grey,
                                      ),
                                    ),
                                  )
                                else
                                  for (final donation in visibleList)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: _DonationTile(
                                        donation: donation,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const TrackDonationScreen(),
                                          ),
                                        ).then((_) => fetchDonorData()),
                                      ),
                                    ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  decoration: const BoxDecoration(
                    color: AppPalette.white,
                    border: Border(top: BorderSide(color: AppPalette.line)),
                  ),
                  padding: const EdgeInsets.only(top: 8, bottom: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _NavButton(
                        icon: Icons.home,
                        label: 'Home',
                        active: true,
                        onTap: () => setState(() => selectedFilter = 'all'),
                      ),
                      _NavButton(
                        icon: Icons.medication_outlined,
                        label: 'Donate',
                        active: false,
                        onTap: () => _onNavTap(context, 1),
                      ),
                      _NavButton(
                        icon: Icons.assignment_outlined,
                        label: 'History',
                        active: false,
                        onTap: () => _onNavTap(context, 2),
                      ),
                      _NavButton(
                        icon: Icons.person_outline,
                        label: 'Profile',
                        active: false,
                        onTap: () => _onNavTap(context, 3),
                      ),
                    ],
                  ),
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
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final int count;
  final String label;
  final Color background;
  final Color textColor;
  final bool isSelected;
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
          border: isSelected
              ? Border.all(color: textColor, width: 2)
              : Border.all(color: Colors.transparent, width: 2),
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
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final lower = status.toLowerCase();
    Color bgColor = AppPalette.yellow;
    Color txtColor = AppPalette.orangeText;

    if (['completed', 'delivered', 'approved'].contains(lower)) {
      bgColor = AppPalette.green;
      txtColor = AppPalette.greenText;
    } else if ([
      'assigned',
      'riderassigned',
      'in transit',
      'picked up',
      'collected',
    ].contains(lower)) {
      bgColor = AppPalette.blue;
      txtColor = AppPalette.blueText;
    } else if (lower == 'rejected') {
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

class _DonationTile extends StatelessWidget {
  const _DonationTile({required this.donation, required this.onTap});
  final _Donation donation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
                    donation.medicine,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${donation.id} · Qty: ${donation.quantity}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppPalette.grey,
                    ),
                  ),
                ],
              ),
            ),
            _StatusChip(status: donation.status),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 18, color: AppPalette.grey),
          ],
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
