// lib/screens/supervisor/city_transfers_screen.dart

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../theme_colors.dart';
import '../../config.dart';

class _CityTransferItem {
  final int transferId;
  final String code;
  final String title;
  final String fromCity;
  final String toCity;
  final String status;

  _CityTransferItem({
    required this.transferId,
    required this.code,
    required this.title,
    required this.fromCity,
    required this.toCity,
    required this.status,
  });

  factory _CityTransferItem.fromJson(Map<String, dynamic> json) {
    return _CityTransferItem(
      transferId: json['transfer_id'] ?? 0,
      code: json['code'] ?? '#TR-000',
      title: json['title'] ?? '',
      fromCity: json['from_city'] ?? '',
      toCity: json['to_city'] ?? '',
      status: json['status'] ?? 'Requested',
    );
  }
}

class CityTransfersScreen extends StatefulWidget {
  const CityTransfersScreen({super.key});

  @override
  State<CityTransfersScreen> createState() => _CityTransfersScreenState();
}

class _CityTransfersScreenState extends State<CityTransfersScreen> {
  final String baseUrl = ApiConfig.baseUrl;

  bool isLoading = true;
  List<_CityTransferItem> transfersList = [];

  @override
  void initState() {
    super.initState();
    fetchTransfers();
  }

  Future<void> fetchTransfers() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/supervisor/city-transfers'),
      );
      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          transfersList = (data['transfers'] as List)
              .map((item) => _CityTransferItem.fromJson(item))
              .toList();
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  Color getBadgeBg(String status) {
    if (status == 'In Transit') return AppPalette.blue;
    if (status == 'Delivered') return AppPalette.green;
    return AppPalette.yellow;
  }

  Color getBadgeText(String status) {
    if (status == 'In Transit') return AppPalette.blueText;
    if (status == 'Delivered') return AppPalette.greenText;
    return AppPalette.orangeText;
  }

  Widget buildTransferCard(_CityTransferItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppPalette.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Medicine Title & Status Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.black,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.code,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppPalette.grey,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: getBadgeBg(item.status),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    item.status,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: getBadgeText(item.status),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Grey Route Box: From -> To
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: AppPalette.fieldBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text(
                    item.fromCity,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.black,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(
                    Icons.arrow_forward,
                    size: 16,
                    color: AppPalette.teal,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    item.toCity,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.black,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.white,
      body: SafeArea(
        child: Column(
          children: [
            // Top App Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppPalette.fieldBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.chevron_left,
                        color: AppPalette.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Text(
                    'Inter-City Transfers',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                ],
              ),
            ),

            // Mint Info Banner
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.mint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Warehouse Managers request transfers between cities.\nThe Admin can watch every transfer.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: AppPalette.teal,
                  ),
                ),
              ),
            ),

            // Transfers List
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
                child: isLoading
                    ? const Padding(
                        padding: EdgeInsets.only(top: 60),
                        child: Center(
                          child: Text(
                            'Loading transfers...',
                            style: TextStyle(
                              fontSize: 15,
                              color: AppPalette.grey,
                            ),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          if (transfersList.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 40),
                              child: Text(
                                'No inter-city transfers yet.',
                                style: TextStyle(color: AppPalette.grey),
                              ),
                            )
                          else
                            for (final item in transfersList)
                              buildTransferCard(item),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
