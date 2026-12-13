// lib/screens/ngo/order_tracking_screen.dart

import 'package:flutter/material.dart';
import '../../theme_colors.dart';

class OrderTrackingScreen extends StatelessWidget {
  final Map order;

  const OrderTrackingScreen({super.key, required this.order});

  int _resolveStepIndex(String rawStatus) {
    final s = rawStatus.trim().toLowerCase();
    if (s == 'delivered' || s == 'completed') return 3;
    if (s == 'riderassigned' ||
        s == 'in transit' ||
        s == 'en route' ||
        s == 'en_route') {
      return 2;
    }
    if (s == 'stock_verified' ||
        s == 'van_prepared' ||
        s == 'dispatched' ||
        s == 'van prepared' ||
        s == 'packed') {
      return 1;
    }
    return 0;
  }

  String _formatStatusLabel(String rawStatus) {
    final s = rawStatus.trim().toLowerCase();
    if (s == 'delivered' || s == 'completed') return 'Delivered';
    if (s == 'riderassigned' ||
        s == 'in transit' ||
        s == 'en route' ||
        s == 'en_route') {
      return 'Rider En Route';
    }
    if (s == 'stock_verified' ||
        s == 'van_prepared' ||
        s == 'dispatched' ||
        s == 'van prepared' ||
        s == 'packed') {
      return 'Dispatched';
    }
    if (s == 'rejected') return 'Rejected';
    return 'Request Sent';
  }

  @override
  Widget build(BuildContext context) {
    final code = (order['order_code'] ?? '#NGO204').toString();
    final ngoName = (order['ngo_name'] ?? 'ABC Welfare Trust').toString();
    final city = (order['city'] ?? '').toString().trim();
    final rawStatus = (order['status'] ?? 'pending').toString();
    final displayStatus = _formatStatusLabel(rawStatus);
    final currentStep = _resolveStepIndex(rawStatus);
    final deliveryAddress = (order['delivery_address'] ?? '').toString().trim();
    final reason = (order['reason'] ?? '')
        .toString()
        .replaceAll(RegExp(r'\s*\[Transferred from.*?\]'), '')
        .trim();

    final medsList = (order['medicines_summary'] ?? '')
        .toString()
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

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
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppPalette.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppPalette.line),
                      ),
                      child: const Icon(
                        Icons.chevron_left,
                        color: AppPalette.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Text(
                    'Order Tracking',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          code,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: AppPalette.teal,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDE9FE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            displayStatus,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF5A45D6),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      city.isNotEmpty ? '$ngoName, $city' : ngoName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.black,
                      ),
                    ),
                    if (medsList.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      for (int i = 0; i < medsList.length; i++) ...[
                        if (i > 0) const Divider(height: 18),
                        Row(
                          children: [
                            const Icon(
                              Icons.medication_outlined,
                              size: 18,
                              color: AppPalette.teal,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                medsList[i],
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: AppPalette.black,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppPalette.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppPalette.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Progress',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.black,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _progressStep(
                      title: 'Request Sent',
                      stepNumber: '1',
                      isDone: currentStep > 0,
                      isActive: currentStep == 0,
                      showLine: true,
                    ),
                    _progressStep(
                      title: 'Order Confirmed & Dispatched',
                      stepNumber: '2',
                      isDone: currentStep > 1,
                      isActive: currentStep == 1,
                      showLine: true,
                    ),
                    _progressStep(
                      title: 'Rider En Route',
                      stepNumber: '3',
                      isDone: currentStep > 2,
                      isActive: currentStep == 2,
                      showLine: true,
                    ),
                    _progressStep(
                      title: 'Delivered',
                      stepNumber: '4',
                      isDone: currentStep >= 3,
                      isActive: false,
                      showLine: false,
                    ),
                  ],
                ),
              ),
              if (deliveryAddress.isNotEmpty || reason.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppPalette.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppPalette.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Delivery Information',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppPalette.black,
                        ),
                      ),
                      if (deliveryAddress.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _detailRow('Delivery Address', deliveryAddress),
                      ],
                      if (deliveryAddress.isNotEmpty && reason.isNotEmpty)
                        const Divider(height: 20),
                      if (reason.isNotEmpty) _detailRow('Reason', reason),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _progressStep({
    required String title,
    String stepNumber = '',
    required bool isDone,
    required bool isActive,
    required bool showLine,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: (isDone || isActive)
                    ? AppPalette.teal
                    : AppPalette.fieldBg,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: isDone
                    ? const Icon(Icons.check, size: 15, color: Colors.white)
                    : Text(
                        stepNumber,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isActive ? Colors.white : AppPalette.grey,
                        ),
                      ),
              ),
            ),
            if (showLine)
              Container(
                width: 2,
                height: 26,
                color: (isDone || isActive) ? AppPalette.teal : AppPalette.line,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: (isDone || isActive)
                    ? AppPalette.black
                    : AppPalette.grey,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13.5, color: AppPalette.grey),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppPalette.black,
            ),
          ),
        ),
      ],
    );
  }
}
