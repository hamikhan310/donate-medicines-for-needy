// lib/screens/donor/track_donations.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../session.dart';
import '../../theme_colors.dart';
import '../../config.dart';

class TrackDonationScreen extends StatefulWidget {
  const TrackDonationScreen({super.key});

  @override
  State<TrackDonationScreen> createState() => _TrackDonationScreenState();
}

class _TrackDonationScreenState extends State<TrackDonationScreen> {
  bool _isLoading = true;
  final String baseUrl = ApiConfig.baseUrl;
  List<dynamic> _donations = [];

  @override
  void initState() {
    super.initState();
    _fetchTrackData();
  }

  Future<void> _fetchTrackData() async {
    try {
      if (UserSession.loggedInEmail == null) {
        await UserSession.loadSession();
      }
      final email = (UserSession.loggedInEmail ?? '').trim();
      final url = Uri.parse('$baseUrl?email=${Uri.encodeComponent(email)}');
      final response = await http.get(url);
      final data = jsonDecode(response.body);

      if (!mounted) return;
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          _donations = data['donations'] ?? [];
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Widget _detailLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(color: Colors.black87, fontSize: 13.5),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }

  void _showDonationPopup(Map<String, dynamic> item) {
    final List itemsList = List.from(item['items'] ?? []);
    final lat = item['pickup_lat'];
    final lng = item['pickup_lng'];
    final coords = (lat != null && lng != null)
        ? 'Lat: $lat, Lng: $lng'
        : 'N/A';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item['medicine'] ?? 'Donation Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _detailLine('Donation ID', '${item['id'] ?? ''}'),
              _detailLine('Status', '${item['status'] ?? 'pending'}'),
              _detailLine('Quantity', '${item['quantity'] ?? '0 units'}'),
              _detailLine(
                'Submitted Date',
                '${item['submitted_date'] ?? 'N/A'}',
              ),
              _detailLine(
                'Assigned Rider',
                '${item['rider_name'] ?? 'Not Assigned'}',
              ),
              _detailLine(
                'Pickup Address',
                '${item['pickup_address'] ?? 'N/A'}',
              ),
              _detailLine('Map Coordinates', coords),
              if ((item['notes'] ?? '').toString().trim().isNotEmpty)
                _detailLine('Notes', '${item['notes']}'),
              if (itemsList.isNotEmpty) ...[
                const Divider(height: 16),
                const Text(
                  'Medicines',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                ...itemsList.map((m) {
                  final med = Map<String, dynamic>.from(m as Map);
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppPalette.fieldBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${med['medicine_name'] ?? 'Medicine'}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text('Formula: ${med['generic_name'] ?? 'N/A'}'),
                        Text('Category: ${med['category'] ?? 'Other'}'),
                        Text(
                          'Qty: ${med['quantity'] ?? 0} ${med['unit'] ?? 'units'} | Exp: ${med['expiry_date'] ?? 'N/A'}',
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Track Donations'),
        backgroundColor: AppPalette.teal,
        foregroundColor: AppPalette.white,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppPalette.teal),
            )
          : _donations.isEmpty
          ? const Center(child: Text('No active donations to track.'))
          : ListView.builder(
              itemCount: _donations.length,
              padding: const EdgeInsets.all(16),
              itemBuilder: (context, index) {
                final item = Map<String, dynamic>.from(
                  _donations[index] as Map,
                );
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showDonationPopup(item),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['medicine'] ?? '',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('Donation ID: ${item['id']}'),
                          Text('Quantity: ${item['quantity']}'),
                          Text('Submitted Date: ${item['submitted_date']}'),
                          Text('Assigned Rider: ${item['rider_name']}'),
                          const SizedBox(height: 8),
                          Chip(label: Text('Status: ${item['status']}')),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
