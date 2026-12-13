// lib/screens/donor/donate_medicine.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../session.dart';
import '../../theme_colors.dart';
import '../../config.dart';

class MedicineModel {
  final int medicineId;
  final String name;
  final String genericName;
  final String medicineType;
  final int shelfLifeMonths;

  MedicineModel({
    required this.medicineId,
    required this.name,
    required this.genericName,
    required this.medicineType,
    required this.shelfLifeMonths,
  });

  factory MedicineModel.fromJson(Map<String, dynamic> json) {
    return MedicineModel(
      medicineId: json['medicine_id'],
      name: json['name'] ?? '',
      genericName: json['generic_name'] ?? 'N/A',
      medicineType: json['medicine_type'] ?? 'Other',
      shelfLifeMonths: json['shelf_life_months'] ?? 0,
    );
  }
}

class DonationCartItem {
  final MedicineModel medicine;
  final String category;
  final int quantity;
  final String expiryDate;

  DonationCartItem({
    required this.medicine,
    required this.category,
    required this.quantity,
    required this.expiryDate,
  });
}

class DonateMedicineScreen extends StatefulWidget {
  const DonateMedicineScreen({super.key});

  @override
  State<DonateMedicineScreen> createState() => _DonateMedicineScreenState();
}

class _DonateMedicineScreenState extends State<DonateMedicineScreen> {
  static const int minDonationQty = 10;
  static const int minExpiryDays = 7;
  static const String shortExpiryMsg =
      'medicines less than 7 days cannot be donated sorry';

  final String baseUrl = ApiConfig.baseUrl;

  List<MedicineModel> allMedicines = [];
  final List<DonationCartItem> cartItems = [];

  bool isLoadingMedicines = true;
  bool isSubmitting = false;
  bool isResolvingAddress = false;
  bool isFetchingLiveLocation = false;

  String savedAddress = '';
  LatLng? savedLatLng;

  bool useSavedAddress = true;
  LatLng? pickedLatLng;
  String? pickedAddress;

  final MapController _mapController = MapController();
  final notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initScreen();
  }

  @override
  void dispose() {
    notesController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  int _daysUntil(DateTime date) {
    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final targetUtc = DateTime.utc(date.year, date.month, date.day);
    return targetUtc.difference(todayUtc).inDays;
  }

  bool _hasAtLeastSevenDaysLeft(DateTime date) {
    return _daysUntil(date) >= minExpiryDays;
  }

  bool _isExpiryStringValid(String expiryStr) {
    final parts = expiryStr.trim().split('-');
    if (parts.length != 3) return false;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return false;
    final today = DateTime.now();
    final todayUtc = DateTime.utc(today.year, today.month, today.day);
    final targetUtc = DateTime.utc(y, m, d);
    return targetUtc.difference(todayUtc).inDays >= minExpiryDays;
  }

  Future<void> _initScreen() async {
    await Future.wait([fetchMedicines(), fetchSavedLocation()]);
  }

  Future<void> fetchMedicines() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/donor/medicines'));
      final data = jsonDecode(res.body);
      if (!mounted) return;

      if (res.statusCode == 200 && data['success'] == true) {
        final rawList = List.from(data['medicines'] ?? []);
        setState(() {
          allMedicines = rawList.map((e) => MedicineModel.fromJson(e)).toList();
          isLoadingMedicines = false;
        });
      } else {
        setState(() => isLoadingMedicines = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoadingMedicines = false);
      _showMsg('Failed to load medicines: $e', isError: true);
    }
  }

  Future<void> fetchSavedLocation() async {
    try {
      if (UserSession.loggedInEmail == null ||
          UserSession.loggedInEmail!.isEmpty) {
        await UserSession.loadSession();
      }
      final email = (UserSession.loggedInEmail ?? '').trim();
      if (email.isEmpty) return;

      final res = await http.get(
        Uri.parse(
          '$baseUrl/api/donor/saved-location?email=${Uri.encodeComponent(email)}',
        ),
      );
      final data = jsonDecode(res.body);
      if (!mounted) return;

      if (res.statusCode == 200 && data['success'] == true) {
        final lat = data['latitude'] != null
            ? double.tryParse('${data['latitude']}')
            : null;
        final lng = data['longitude'] != null
            ? double.tryParse('${data['longitude']}')
            : null;
        final addr = (data['address'] ?? '').toString().trim();

        setState(() {
          savedAddress = addr;
          if (lat != null && lng != null) {
            savedLatLng = LatLng(lat, lng);
          }
          if (useSavedAddress && savedLatLng != null) {
            pickedLatLng = savedLatLng;
            pickedAddress = addr.isNotEmpty
                ? addr
                : 'Saved Location (${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)})';
          }
        });

        if (useSavedAddress && savedLatLng != null) {
          _mapController.move(savedLatLng!, 14.0);
        }
      }
    } catch (_) {}
  }

  void _applySavedAddress() {
    if (savedLatLng == null && savedAddress.isEmpty) {
      _showMsg(
        'No saved donor address found. Please pick live or map location.',
        isError: true,
      );
      return;
    }

    final point = savedLatLng ?? const LatLng(33.6844, 73.0479);
    setState(() {
      useSavedAddress = true;
      pickedLatLng = point;
      pickedAddress = savedAddress.isNotEmpty
          ? savedAddress
          : 'Saved Location (${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)})';
    });
    _mapController.move(point, 14.0);
  }

  Future<String> _reverseGeocodeEnglish(
    double latitude,
    double longitude,
  ) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=$latitude&lon=$longitude&accept-language=en',
      );
      final res = await http.get(
        uri,
        headers: {
          'User-Agent': 'DonateMedicinesApp/1.0',
          'Accept-Language': 'en',
        },
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final display = (data['display_name'] ?? '').toString().trim();
        if (display.isNotEmpty) return display;
      }
    } catch (_) {}
    return 'Pinned Location (${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)})';
  }

  Future<void> _pickLiveAddress() async {
    setState(() {
      useSavedAddress = false;
      isFetchingLiveLocation = true;
    });

    try {
      double liveLat = savedLatLng?.latitude ?? 33.6844;
      double liveLng = savedLatLng?.longitude ?? 73.0479;
      String liveAddr = '';

      try {
        final ipRes = await http.get(Uri.parse('https://ipapi.co/json/'));
        if (ipRes.statusCode == 200) {
          final ipData = jsonDecode(ipRes.body);
          final parsedLat = double.tryParse('${ipData['latitude'] ?? ''}');
          final parsedLng = double.tryParse('${ipData['longitude'] ?? ''}');
          if (parsedLat != null && parsedLng != null) {
            liveLat = parsedLat;
            liveLng = parsedLng;
          }
          final cityPart = (ipData['city'] ?? '').toString().trim();
          final regionPart = (ipData['region'] ?? '').toString().trim();
          final countryPart = (ipData['country_name'] ?? '').toString().trim();
          liveAddr = [
            cityPart,
            regionPart,
            countryPart,
          ].where((s) => s.isNotEmpty).join(', ');
        }
      } catch (_) {}

      if (liveAddr.isEmpty) {
        liveAddr = await _reverseGeocodeEnglish(liveLat, liveLng);
      }

      if (!mounted) return;
      final point = LatLng(liveLat, liveLng);
      setState(() {
        pickedLatLng = point;
        pickedAddress = liveAddr;
      });
      _mapController.move(point, 14.0);
    } finally {
      if (mounted) setState(() => isFetchingLiveLocation = false);
    }
  }

  Future<void> _onMapTap(TapPosition tapPosition, LatLng point) async {
    setState(() {
      useSavedAddress = false;
      pickedLatLng = point;
      isResolvingAddress = true;
      pickedAddress =
          'Pinned Location (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)})';
    });

    final display = await _reverseGeocodeEnglish(
      point.latitude,
      point.longitude,
    );
    if (mounted) {
      setState(() {
        pickedAddress = display;
        isResolvingAddress = false;
      });
    }
  }

  Future<void> _pickExpiryDateInModal(
    BuildContext modalContext,
    DateTime? currentDate,
    void Function(DateTime? picked, String? error) onResult,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final minValidDate = today.add(const Duration(days: minExpiryDays));
    final initial =
        (currentDate != null && _hasAtLeastSevenDaysLeft(currentDate))
        ? currentDate
        : minValidDate;

    final picked = await showDatePicker(
      context: modalContext,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(now.year + 10),
    );
    if (picked == null) return;

    if (!_hasAtLeastSevenDaysLeft(picked)) {
      onResult(null, shortExpiryMsg);
      return;
    }
    onResult(picked, null);
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  void _openSearchMedicineSheet() {
    if (allMedicines.isEmpty) return;

    final searchCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '$minDonationQty');
    MedicineModel? selectedMed;
    DateTime? chosenExpiry;
    String? modalError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final query = searchCtrl.text.trim().toLowerCase();
            final filtered = allMedicines.where((med) {
              return query.isEmpty ||
                  med.name.toLowerCase().contains(query) ||
                  med.genericName.toLowerCase().contains(query) ||
                  med.medicineType.toLowerCase().contains(query);
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Search & Add Medicine',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search medicine name, formula, or type...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: AppPalette.fieldBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: filtered.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(
                              child: Text('No matching medicine found.'),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (_, index) {
                              final med = filtered[index];
                              final isSelected =
                                  selectedMed?.medicineId == med.medicineId &&
                                  selectedMed?.name == med.name;

                              return ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                tileColor: isSelected
                                    ? AppPalette.mint.withValues(alpha: 0.45)
                                    : null,
                                title: Text(
                                  med.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${med.genericName} • ${med.medicineType}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: isSelected
                                    ? const Icon(
                                        Icons.check_circle,
                                        color: AppPalette.teal,
                                      )
                                    : null,
                                onTap: () {
                                  setModalState(() {
                                    selectedMed = med;
                                    modalError = null;
                                  });
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (_) {
                            if (modalError != null) {
                              setModalState(() => modalError = null);
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Quantity (min 10)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => _pickExpiryDateInModal(
                            ctx,
                            chosenExpiry,
                            (picked, err) {
                              setModalState(() {
                                chosenExpiry = picked;
                                modalError = err;
                              });
                            },
                          ),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Expiry Date',
                              border: const OutlineInputBorder(),
                              enabledBorder: OutlineInputBorder(
                                borderSide: BorderSide(
                                  color: modalError == shortExpiryMsg
                                      ? Colors.red
                                      : AppPalette.grey,
                                ),
                              ),
                            ),
                            child: Text(
                              chosenExpiry != null
                                  ? _formatDate(chosenExpiry!)
                                  : 'Pick date',
                              style: TextStyle(
                                fontSize: 14,
                                color: chosenExpiry != null
                                    ? AppPalette.black
                                    : AppPalette.grey,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (modalError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.red.shade300),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: Colors.red,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              modalError!,
                              style: const TextStyle(
                                color: Colors.red,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.teal,
                      foregroundColor: AppPalette.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      if (selectedMed == null) {
                        setModalState(() {
                          modalError =
                              'Please select a medicine from the list.';
                        });
                        return;
                      }
                      final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                      if (qty < minDonationQty) {
                        setModalState(() {
                          modalError =
                              'Minimum quantity is $minDonationQty units for each donation.';
                        });
                        return;
                      }
                      if (chosenExpiry == null) {
                        setModalState(() {
                          modalError =
                              modalError ??
                              'Please select a valid expiry date (at least 7 days left).';
                        });
                        return;
                      }
                      if (!_hasAtLeastSevenDaysLeft(chosenExpiry!)) {
                        setModalState(() {
                          chosenExpiry = null;
                          modalError = shortExpiryMsg;
                        });
                        return;
                      }

                      setState(() {
                        cartItems.add(
                          DonationCartItem(
                            medicine: selectedMed!,
                            category: selectedMed!.medicineType,
                            quantity: qty,
                            expiryDate: _formatDate(chosenExpiry!),
                          ),
                        );
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text(
                      'Add to Donation',
                      style: TextStyle(fontWeight: FontWeight.bold),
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

  Future<void> submitDonation() async {
    if (isSubmitting) return;

    if (cartItems.isEmpty) {
      _showMsg('Please search and add at least one medicine.', isError: true);
      return;
    }

    if (cartItems.any((item) => item.quantity < minDonationQty)) {
      _showMsg(
        'Minimum quantity is $minDonationQty units for each donation.',
        isError: true,
      );
      return;
    }

    if (cartItems.any((item) => !_isExpiryStringValid(item.expiryDate))) {
      _showMsg(shortExpiryMsg, isError: true);
      return;
    }

    if (pickedLatLng == null || (pickedAddress ?? '').trim().isEmpty) {
      _showMsg(
        'Please use saved donor address or pick live/map location.',
        isError: true,
      );
      return;
    }

    setState(() => isSubmitting = true);

    try {
      if (UserSession.loggedInEmail == null ||
          UserSession.loggedInEmail!.isEmpty) {
        await UserSession.loadSession();
      }

      final res = await http.post(
        Uri.parse('$baseUrl/api/donor/donate-medicine'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': UserSession.loggedInEmail ?? '',
          'pickup_address': pickedAddress,
          'pickup_lat': pickedLatLng!.latitude,
          'pickup_lng': pickedLatLng!.longitude,
          'notes': notesController.text.trim(),
          'items': cartItems
              .map(
                (i) => {
                  'medicine_id': i.medicine.medicineId,
                  'category_name': i.category,
                  'quantity': i.quantity,
                  'unit': 'units',
                  'expiry_date': i.expiryDate,
                },
              )
              .toList(),
        }),
      );

      final data = jsonDecode(res.body);
      if (!mounted) return;
      setState(() => isSubmitting = false);

      if (res.statusCode == 200 && data['success'] == true) {
        _showMsg(data['message'] ?? 'Donation submitted!', isError: false);
        Navigator.pop(context, true);
      } else {
        _showMsg(data['message'] ?? 'Submission failed!', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => isSubmitting = false);
      _showMsg('Connection error: $e', isError: true);
    }
  }

  void _showMsg(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red : AppPalette.teal,
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: AppPalette.grey,
        ),
      ),
    );
  }

  Widget _buildZoomButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppPalette.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: AppPalette.black, size: 20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mapCenter =
        pickedLatLng ?? savedLatLng ?? const LatLng(33.6844, 73.0479);
    final canPop = Navigator.canPop(context);

    return Scaffold(
      backgroundColor: AppPalette.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (canPop) ...[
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
                  ],
                  const Text(
                    'Donate Medicine',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _label('Medicines *'),
                  TextButton.icon(
                    onPressed: isLoadingMedicines
                        ? null
                        : _openSearchMedicineSheet,
                    icon: const Icon(
                      Icons.search,
                      size: 18,
                      color: AppPalette.teal,
                    ),
                    label: const Text(
                      'Search Medicine',
                      style: TextStyle(
                        color: AppPalette.teal,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: isLoadingMedicines ? null : _openSearchMedicineSheet,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.fieldBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search,
                        color: AppPalette.grey,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isLoadingMedicines
                              ? 'Loading medicines...'
                              : 'Search medicine by name or formula...',
                          style: const TextStyle(
                            fontSize: 14.5,
                            color: AppPalette.grey,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.add_circle_outline,
                        color: AppPalette.teal,
                      ),
                    ],
                  ),
                ),
              ),

              if (cartItems.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (int i = 0; i < cartItems.length; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.fieldBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppPalette.line),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cartItems[i].medicine.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppPalette.black,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${cartItems[i].category} • ${cartItems[i].quantity} units • Exp: ${cartItems[i].expiryDate}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppPalette.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          onPressed: () {
                            setState(() => cartItems.removeAt(i));
                          },
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 18),

              _label('Pickup Location *'),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _applySavedAddress,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: useSavedAddress
                            ? AppPalette.mint.withValues(alpha: 0.5)
                            : AppPalette.white,
                        foregroundColor: AppPalette.teal,
                        side: BorderSide(
                          color: useSavedAddress
                              ? AppPalette.teal
                              : AppPalette.line,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.bookmark_outline, size: 18),
                      label: const Text('Saved Address'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isFetchingLiveLocation
                          ? null
                          : _pickLiveAddress,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: !useSavedAddress
                            ? AppPalette.mint.withValues(alpha: 0.5)
                            : AppPalette.white,
                        foregroundColor: AppPalette.teal,
                        side: BorderSide(
                          color: !useSavedAddress
                              ? AppPalette.teal
                              : AppPalette.line,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: isFetchingLiveLocation
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location, size: 18),
                      label: const Text('Live Address'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              Container(
                height: 210,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppPalette.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: mapCenter,
                        initialZoom: 13.0,
                        minZoom: 3.0,
                        maxZoom: 18.0,
                        onTap: _onMapTap,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.donatemedicines.app',
                        ),
                        if (pickedLatLng != null)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: pickedLatLng!,
                                width: 42,
                                height: 42,
                                child: const Icon(
                                  Icons.location_on,
                                  color: Colors.red,
                                  size: 38,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Column(
                        children: [
                          _buildZoomButton(
                            icon: Icons.add,
                            onTap: () {
                              final currentZoom = _mapController.camera.zoom;
                              if (currentZoom < 18.0) {
                                _mapController.move(
                                  _mapController.camera.center,
                                  currentZoom + 1,
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          _buildZoomButton(
                            icon: Icons.remove,
                            onTap: () {
                              final currentZoom = _mapController.camera.zoom;
                              if (currentZoom > 3.0) {
                                _mapController.move(
                                  _mapController.camera.center,
                                  currentZoom - 1,
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.fieldBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.pin_drop_outlined,
                      color: AppPalette.teal,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isResolvingAddress
                            ? 'Fetching pinned address...'
                            : (pickedAddress ??
                                  'Choose Saved Address, Live Address, or tap on the map.'),
                        style: TextStyle(
                          fontSize: 13,
                          color: pickedAddress == null
                              ? AppPalette.grey
                              : AppPalette.black,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              _label('Notes (Optional)'),
              Container(
                decoration: BoxDecoration(
                  color: AppPalette.fieldBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TextField(
                  controller: notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Additional pickup instructions...',
                    hintStyle: TextStyle(color: AppPalette.grey, fontSize: 14),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppPalette.mint.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Minimum 10 units per medicine item and at least 7 days before expiry. Unused, unexpired medicines are routed to your local warehouse and verified NGOs.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: AppPalette.teal,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 22),

              InkWell(
                onTap: isSubmitting ? null : submitDonation,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: isSubmitting ? AppPalette.grey : AppPalette.teal,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      isSubmitting
                          ? 'Submitting...'
                          : (cartItems.isNotEmpty
                                ? 'Confirm Donation (${cartItems.length} Medicine${cartItems.length > 1 ? 's' : ''})'
                                : 'Confirm Donation'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
