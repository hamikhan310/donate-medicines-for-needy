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
    required this.expiryDate,
    required this.pickupAddress,
  });

  final int donationId;
  final String id;
  final String medicine;
  final int quantity;
  final String unit;
  String status;
  final String category;
  final String expiryDate;
  final String pickupAddress;

  factory _Donation.fromJson(Map<String, dynamic> json) {
    return _Donation(
      donationId: json['donation_id'] ?? 0,
      id: json['id'] ?? '#D000',
      medicine: json['medicine'] ?? '',
      quantity: json['quantity'] ?? 0,
      unit: json['unit'] ?? 'units',
      status: json['status'] ?? 'Pending',
      category: json['category'] ?? 'pending',
      expiryDate: (json['expiry_date'] ?? 'N/A').toString(),
      pickupAddress: (json['pickup_address'] ?? 'N/A').toString(),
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

  List<_Donation> myDonations = [];

  @override
  void initState() {
    super.initState();
    fetchDonorData();
  }

  String _classifyStatus(String rawStatus, String rawCategory) {
    final st = rawStatus.trim().toLowerCase();
    final cat = rawCategory.trim().toLowerCase();

    if (st == 'rejected' ||
        st == 'cancelled' ||
        st == 'declined' ||
        cat == 'rejected') {
      return 'rejected';
    }
    if (st == 'delivered' ||
        st == 'completed' ||
        st == 'sorted' ||
        cat == 'completed') {
      return 'completed';
    }
    if (st == 'transit' ||
        st == 'in transit' ||
        st == 'in_transit' ||
        st == 'collected' ||
        st == 'picked' ||
        st == 'picked up' ||
        st == 'picked_up' ||
        st == 'pickedup' ||
        st == 'en_route' ||
        cat == 'pickups' ||
        cat == 'in_transit') {
      return 'pickups';
    }
    return 'pending';
  }

  List<_Donation> _deduplicateDonations(List<_Donation> items) {
    final Map<int, _Donation> uniqueById = {};
    for (final item in items) {
      uniqueById[item.donationId] = item;
    }
    return uniqueById.values.toList();
  }

  int get totalDonationsCount => myDonations.length;

  int get pendingDonationsCount => myDonations
      .where((d) => _classifyStatus(d.status, d.category) == 'pending')
      .length;

  int get pickupsDonationsCount => myDonations
      .where((d) => _classifyStatus(d.status, d.category) == 'pickups')
      .length;

  int get completedDonationsCount => myDonations
      .where((d) => _classifyStatus(d.status, d.category) == 'completed')
      .length;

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
          final parsed = (data['donations'] as List? ?? [])
              .map((item) => _Donation.fromJson(item))
              .toList();
          setState(() {
            donorName = data['donor_name'] ?? 'Donor';
            donatedTotal = data['total_donated'] ?? 0;
            myDonations = _deduplicateDonations(parsed);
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

  void _openFilteredDonationsScreen(String filter) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DonorFilteredDonationsScreen(
          initialFilter: filter,
          donations: myDonations,
        ),
      ),
    );
    fetchDonorData();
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
                                        count: totalDonationsCount,
                                        label: 'Total Donations',
                                        background: AppPalette.mint,
                                        textColor: AppPalette.teal,
                                        onTap: () =>
                                            _openFilteredDonationsScreen('all'),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: _StatCard(
                                        icon: Icons.hourglass_empty,
                                        count: pendingDonationsCount,
                                        label: 'Pending',
                                        background: AppPalette.yellow,
                                        textColor: AppPalette.orangeText,
                                        onTap: () =>
                                            _openFilteredDonationsScreen(
                                              'pending',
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
                                        count: pickupsDonationsCount,
                                        label: 'Pickups',
                                        background: AppPalette.blue,
                                        textColor: AppPalette.blueText,
                                        onTap: () =>
                                            _openFilteredDonationsScreen(
                                              'pickups',
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: _StatCard(
                                        icon: Icons.check_circle_outline,
                                        count: completedDonationsCount,
                                        label: 'Completed',
                                        background: AppPalette.green,
                                        textColor: AppPalette.greenText,
                                        onTap: () =>
                                            _openFilteredDonationsScreen(
                                              'completed',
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
                                const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'My Donations',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: AppPalette.black,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                if (myDonations.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 20),
                                    child: Text(
                                      'No donations found yet.',
                                      style: TextStyle(color: AppPalette.grey),
                                    ),
                                  )
                                else
                                  for (final donation in myDonations)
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
                        onTap: () {},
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

class DonorFilteredDonationsScreen extends StatefulWidget {
  const DonorFilteredDonationsScreen({
    super.key,
    required this.initialFilter,
    required this.donations,
  });

  final String initialFilter;
  final List<_Donation> donations;

  @override
  State<DonorFilteredDonationsScreen> createState() =>
      _DonorFilteredDonationsScreenState();
}

class _DonorFilteredDonationsScreenState
    extends State<DonorFilteredDonationsScreen> {
  late String _selectedFilter;
  late List<_Donation> _uniqueDonations;

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
    final Map<int, _Donation> uniqueMap = {};
    for (final d in widget.donations) {
      uniqueMap[d.donationId] = d;
    }
    _uniqueDonations = uniqueMap.values.toList();
  }

  String _classifyStatus(String rawStatus, String rawCategory) {
    final st = rawStatus.trim().toLowerCase();
    final cat = rawCategory.trim().toLowerCase();

    if (st == 'rejected' ||
        st == 'cancelled' ||
        st == 'declined' ||
        cat == 'rejected') {
      return 'rejected';
    }
    if (st == 'delivered' ||
        st == 'completed' ||
        st == 'sorted' ||
        cat == 'completed') {
      return 'completed';
    }
    if (st == 'transit' ||
        st == 'in transit' ||
        st == 'in_transit' ||
        st == 'collected' ||
        st == 'picked' ||
        st == 'picked up' ||
        st == 'picked_up' ||
        st == 'pickedup' ||
        st == 'en_route' ||
        cat == 'pickups' ||
        cat == 'in_transit') {
      return 'pickups';
    }
    return 'pending';
  }

  int _countFor(String key) {
    if (key == 'all') return _uniqueDonations.length;
    return _uniqueDonations
        .where((d) => _classifyStatus(d.status, d.category) == key)
        .length;
  }

  List<_Donation> get _filteredList {
    if (_selectedFilter == 'all') return _uniqueDonations;
    return _uniqueDonations
        .where((d) => _classifyStatus(d.status, d.category) == _selectedFilter)
        .toList();
  }

  String get _pageTitle {
    switch (_selectedFilter) {
      case 'pending':
        return 'Pending Donations';
      case 'pickups':
        return 'Pickups / In Transit';
      case 'completed':
        return 'Completed Donations';
      default:
        return 'All My Donations';
    }
  }

  Widget _chip(String label, String key) {
    final bool active = _selectedFilter == key;
    return ChoiceChip(
      label: Text('$label (${_countFor(key)})'),
      selected: active,
      selectedColor: AppPalette.teal,
      backgroundColor: AppPalette.fieldBg,
      labelStyle: TextStyle(
        color: active ? AppPalette.white : AppPalette.black,
        fontWeight: active ? FontWeight.w600 : FontWeight.normal,
        fontSize: 12.5,
      ),
      onSelected: (_) => setState(() => _selectedFilter = key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _filteredList;

    return Scaffold(
      backgroundColor: AppPalette.white,
      appBar: AppBar(
        title: Text(_pageTitle),
        backgroundColor: AppPalette.teal,
        foregroundColor: AppPalette.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Row(
              children: [
                _chip('All', 'all'),
                const SizedBox(width: 8),
                _chip('Pending', 'pending'),
                const SizedBox(width: 8),
                _chip('Pickups', 'pickups'),
                const SizedBox(width: 8),
                _chip('Completed', 'completed'),
              ],
            ),
          ),
          Expanded(
            child: displayed.isEmpty
                ? Center(
                    child: Text(
                      'No ${_pageTitle.toLowerCase()} found.',
                      style: const TextStyle(color: AppPalette.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: displayed.length,
                    itemBuilder: (context, index) {
                      final donation = displayed[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _DonationTile(
                          donation: donation,
                          showFullDetails: true,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const TrackDonationScreen(),
                              ),
                            );
                          },
                        ),
                      );
                    },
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
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final lower = status.trim().toLowerCase();
    Color bgColor = AppPalette.yellow;
    Color txtColor = AppPalette.orangeText;

    if (['completed', 'delivered', 'sorted'].contains(lower)) {
      bgColor = AppPalette.green;
      txtColor = AppPalette.greenText;
    } else if ([
      'transit',
      'in transit',
      'in_transit',
      'picked up',
      'picked_up',
      'pickedup',
      'picked',
      'collected',
      'en_route',
    ].contains(lower)) {
      bgColor = AppPalette.blue;
      txtColor = AppPalette.blueText;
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

class _DonationTile extends StatelessWidget {
  const _DonationTile({
    required this.donation,
    required this.onTap,
    this.showFullDetails = false,
  });

  final _Donation donation;
  final VoidCallback onTap;
  final bool showFullDetails;

  @override
  Widget build(BuildContext context) {
    final expiryText = donation.expiryDate.contains('T')
        ? donation.expiryDate.split('T').first
        : donation.expiryDate;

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                        '${donation.id} · Qty: ${donation.quantity} ${donation.unit}',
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
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: AppPalette.grey,
                ),
              ],
            ),
            if (showFullDetails) ...[
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.event_outlined,
                    size: 15,
                    color: AppPalette.teal,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Expiry: $expiryText',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppPalette.black,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: AppPalette.teal,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      donation.pickupAddress,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppPalette.grey,
                      ),
                    ),
                  ),
                ],
              ),
            ],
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
