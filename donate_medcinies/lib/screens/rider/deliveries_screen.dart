import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme_colors.dart';
import 'pickup_details_screen.dart';

class DeliveriesScreen extends StatelessWidget {
  final List deliveries;
  final Future<void> Function() onRefresh;

  const DeliveriesScreen({
    super.key,
    required this.deliveries,
    required this.onRefresh,
  });

  Future<void> _openDetailsScreen(BuildContext context, Map item) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_rider_task', jsonEncode(item));
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PickupDetailsScreen()),
    );
    await onRefresh();
  }

  Future<void> _showDeliveryPopup(BuildContext context, Map item) async {
    final bool isDelivered =
        (item['status'] ?? '').toString().trim().toLowerCase() == 'delivered';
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
    final String statusText = isDelivered
        ? 'delivered'
        : (item['raw_status'] ?? item['status'] ?? 'picked_up').toString();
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
                _DeliveryInfoRow(
                  label: isNgo ? 'NGO' : 'Donor',
                  value: partyName,
                ),
                _DeliveryInfoRow(label: 'Phone', value: partyPhone),
                _DeliveryInfoRow(label: 'Quantity', value: qtyText),
                _DeliveryInfoRow(
                  label: isNgo ? 'Handover Slot' : 'Pickup Date',
                  value: timeText,
                ),
                if (createdAt.isNotEmpty)
                  _DeliveryInfoRow(label: 'Created', value: createdAt),
                const Divider(height: 18),
                _DeliveryInfoRow(
                  label: isNgo ? 'NGO Address' : 'Pickup Address',
                  value: pickupAddress,
                ),
                _DeliveryInfoRow(label: 'Warehouse', value: warehouseName),
                _DeliveryInfoRow(
                  label: 'Warehouse Address',
                  value: warehouseAddress,
                ),
                if (notes.isNotEmpty) ...[
                  const Divider(height: 18),
                  _DeliveryInfoRow(label: 'Notes', value: notes),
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
                  _openDetailsScreen(context, item);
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
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: AppPalette.teal,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: const SafeArea(
            bottom: false,
            child: Text(
              'Deliveries & Drop-offs',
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
            onRefresh: onRefresh,
            child: deliveries.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 140),
                      Center(
                        child: Text(
                          'No collected items for delivery yet.',
                          style: TextStyle(color: AppPalette.grey),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: deliveries.length,
                    itemBuilder: (context, index) {
                      final item = Map.from(deliveries[index]);
                      final bool isDelivered =
                          (item['status'] ?? '')
                              .toString()
                              .trim()
                              .toLowerCase() ==
                          'delivered';
                      final bool isNgo =
                          (item['task_type'] ?? 'donation') == 'ngo_order';

                      return InkWell(
                        onTap: () => _showDeliveryPopup(context, item),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (item['medicine_name'] ?? 'Medicine')
                                              .toString(),
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: AppPalette.black,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          isNgo
                                              ? '${item['code']} · NGO: ${item['donor_name']}'
                                              : '${item['code']} · Warehouse: ${item['warehouse_address'] ?? item['city']}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: AppPalette.grey,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDelivered
                                          ? AppPalette.green
                                          : AppPalette.yellow,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      isDelivered ? 'delivered' : 'picked up',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDelivered
                                            ? AppPalette.greenText
                                            : AppPalette.orangeText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (!isDelivered) ...[
                                const SizedBox(height: 12),
                                InkWell(
                                  onTap: () =>
                                      _openDetailsScreen(context, item),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    width: double.infinity,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: AppPalette.teal,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Center(
                                      child: Text(
                                        isNgo
                                            ? 'Go to NGO to Deliver'
                                            : 'Go to Warehouse to Drop-off',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: AppPalette.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _DeliveryInfoRow extends StatelessWidget {
  const _DeliveryInfoRow({required this.label, required this.value});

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
