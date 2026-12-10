// lib/screens/donor/history.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../session.dart';
import '../../theme_colors.dart';
import '../../config.dart';


class DonorHistoryScreen extends StatefulWidget {
  const DonorHistoryScreen({super.key});

  @override
  State<DonorHistoryScreen> createState() => _DonorHistoryScreenState();
}

class _DonorHistoryScreenState extends State<DonorHistoryScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  bool _isLoading = true;
  List<dynamic> _history = [];

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    try {
      if (UserSession.loggedInEmail == null) {
        await UserSession.loadSession();
      }
      final email = UserSession.loggedInEmail ?? '';
      final url = Uri.parse(
        '$baseUrl/api/donor-history?email=${Uri.encodeComponent(email)}',
      );
      final response = await http.get(url);
      final data = jsonDecode(response.body);

      if (!mounted) return;
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          _history = data['donations'] ?? [];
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

  Widget _detailRow(String label, String value) {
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

  void _showDetailsPopup(Map<String, dynamic> item) {
    final List itemsList = List.from(item['items'] ?? []);
    final lat = item['pickup_lat'];
    final lng = item['pickup_lng'];
    final coordsText = (lat != null && lng != null)
        ? 'Lat: $lat, Lng: $lng'
        : 'N/A';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item['medicine'] ?? 'Medicine Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _detailRow('Donation ID', '${item['id'] ?? ''}'),
              _detailRow('Status', '${item['status'] ?? 'pending'}'),
              _detailRow('Total Quantity', '${item['quantity'] ?? 0} units'),
              _detailRow(
                'Pickup Address',
                '${item['pickup_address'] ?? 'N/A'}',
              ),
              _detailRow('Map Coordinates', coordsText),
              _detailRow('Date', '${item['created_at'] ?? 'N/A'}'),
              if ((item['notes'] ?? '').toString().trim().isNotEmpty)
                _detailRow('Notes', '${item['notes']}'),
              const Divider(height: 16),
              const Text(
                'Medicines in Donation',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              if (itemsList.isEmpty) ...[
                _detailRow('Medicine', '${item['medicine'] ?? 'Medicine'}'),
                _detailRow(
                  'Generic Formula',
                  '${item['generic_name'] ?? 'N/A'}',
                ),
                _detailRow('Category', '${item['category'] ?? 'Other'}'),
                _detailRow('Expiry Date', '${item['expiry_date'] ?? 'N/A'}'),
              ] else
                ...itemsList.map((m) {
                  final medMap = Map<String, dynamic>.from(m as Map);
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
                          '${medMap['medicine_name'] ?? 'Medicine'}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text('Formula: ${medMap['generic_name'] ?? 'N/A'}'),
                        Text('Category: ${medMap['category'] ?? 'Other'}'),
                        Text(
                          'Qty: ${medMap['quantity'] ?? 0} ${medMap['unit'] ?? 'units'} | Exp: ${medMap['expiry_date'] ?? 'N/A'}',
                        ),
                      ],
                    ),
                  );
                }),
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
        title: const Text('Donation History'),
        backgroundColor: AppPalette.teal,
        foregroundColor: AppPalette.white,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppPalette.teal),
            )
          : _history.isEmpty
          ? const Center(child: Text('No donation history found.'))
          : ListView.builder(
              itemCount: _history.length,
              padding: const EdgeInsets.all(16),
              itemBuilder: (context, index) {
                final item = Map<String, dynamic>.from(_history[index] as Map);
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    title: Text(
                      item['medicine'] ?? 'Medicine',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'ID: ${item['id']} · Qty: ${item['quantity']}',
                    ),
                    trailing: Chip(label: Text(item['status'] ?? 'pending')),
                    onTap: () => _showDetailsPopup(item),
                  ),
                );
              },
            ),
    );
  }
}
