// lib/screens/donor/donate_medicine.dart

import 'dart:convert';
import 'package:flutter/material.dart';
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
  final String baseUrl = ApiConfig.baseUrl;

  List<MedicineModel> allMedicines = [];
  MedicineModel? selectedMedicine;
  String selectedCategoryFilter = 'All';

  bool isLoadingMedicines = true;
  bool isSubmitting = false;

  bool useSavedAddress = true;
  String savedAddress = '';
  double? savedLat;
  double? savedLng;

  LatLng selectedLocation = const LatLng(33.6844, 73.0479);
  final MapController mapController = MapController();

  DateTime? selectedExpiryDate;
  final medicineSearchController = TextEditingController();
  final quantityController = TextEditingController();
  final customAddressController = TextEditingController();
  final notesController = TextEditingController();

  final List<String> filterCategories = [
    'All',
    'Syrup',
    'Tablet',
    'Injection',
    'Other',
  ];
  final List<DonationCartItem> cartItems = [];

  @override
  void initState() {
    super.initState();
    _initScreen();
  }

  @override
  void dispose() {
    medicineSearchController.dispose();
    quantityController.dispose();
    customAddressController.dispose();
    notesController.dispose();
    mapController.dispose();
    super.dispose();
  }

  Future<void> _initScreen() async {
    await fetchMedicines();
    await fetchSavedLocation();
  }

  List<MedicineModel> _getMatchingMedicines(String query) {
    final q = query.trim().toLowerCase();
    return allMedicines.where((med) {
      final matchesText =
          q.isEmpty ||
          med.name.toLowerCase().contains(q) ||
          med.genericName.toLowerCase().contains(q);

      final dbType = med.medicineType.trim().toLowerCase();
      final matchesCat =
          selectedCategoryFilter == 'All' ||
          dbType == selectedCategoryFilter.toLowerCase() ||
          (selectedCategoryFilter == 'Other' &&
              !['syrup', 'tablet', 'injection'].contains(dbType));

      return matchesText && matchesCat;
    }).toList();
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
      if (UserSession.loggedInEmail == null) {
        await UserSession.loadSession();
      }
      final email = UserSession.loggedInEmail ?? '';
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
          savedLat = lat;
          savedLng = lng;
          if (useSavedAddress && lat != null && lng != null) {
            selectedLocation = LatLng(lat, lng);
          }
        });

        if (useSavedAddress && lat != null && lng != null) {
          mapController.move(selectedLocation, 14.0);
        }
      }
    } catch (_) {}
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
    return '';
  }

  void _toggleAddressMode(bool useSaved) {
    setState(() {
      useSavedAddress = useSaved;
      if (useSavedAddress && savedLat != null && savedLng != null) {
        selectedLocation = LatLng(savedLat!, savedLng!);
        mapController.move(selectedLocation, 14.0);
      }
    });
  }

  Future<void> pickExpiryDate() async {
    final now = DateTime.now();
    final minDate = now.add(const Duration(days: 8));
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedExpiryDate ?? minDate,
      firstDate: minDate,
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) {
      setState(() => selectedExpiryDate = picked);
    }
  }

  String formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  void addMedicineToCart() {
    if (selectedMedicine == null) {
      _showMsg(
        'Please search and select a medicine from the list.',
        isError: true,
      );
      return;
    }

    final qty = int.tryParse(quantityController.text.trim()) ?? 0;
    if (qty < 3) {
      _showMsg('Minimum quantity is 3 units.', isError: true);
      return;
    }

    if (selectedExpiryDate == null) {
      _showMsg('Please select expiry date.', isError: true);
      return;
    }

    setState(() {
      cartItems.add(
        DonationCartItem(
          medicine: selectedMedicine!,
          category: selectedMedicine!.medicineType,
          quantity: qty,
          expiryDate: formatDate(selectedExpiryDate!),
        ),
      );
      selectedMedicine = null;
      medicineSearchController.clear();
      quantityController.clear();
      selectedExpiryDate = null;
    });
  }

  Future<void> submitDonation() async {
    if (isSubmitting) return;

    final List<DonationCartItem> itemsToSend = List.from(cartItems);
    if (itemsToSend.isEmpty && selectedMedicine != null) {
      final qty = int.tryParse(quantityController.text.trim()) ?? 0;
      if (qty >= 3 && selectedExpiryDate != null) {
        itemsToSend.add(
          DonationCartItem(
            medicine: selectedMedicine!,
            category: selectedMedicine!.medicineType,
            quantity: qty,
            expiryDate: formatDate(selectedExpiryDate!),
          ),
        );
      }
    }

    if (itemsToSend.isEmpty) {
      _showMsg(
        'Add at least one medicine (qty >= 3 and expiry date).',
        isError: true,
      );
      return;
    }

    setState(() => isSubmitting = true);

    String finalAddress;
    if (useSavedAddress) {
      finalAddress = savedAddress.isNotEmpty
          ? savedAddress
          : 'Saved Location (${selectedLocation.latitude.toStringAsFixed(5)}, ${selectedLocation.longitude.toStringAsFixed(5)})';
    } else if (customAddressController.text.trim().isNotEmpty) {
      finalAddress = customAddressController.text.trim();
    } else {
      final geocoded = await _reverseGeocodeEnglish(
        selectedLocation.latitude,
        selectedLocation.longitude,
      );
      finalAddress = geocoded.isNotEmpty
          ? geocoded
          : 'Pinned Location (${selectedLocation.latitude.toStringAsFixed(5)}, ${selectedLocation.longitude.toStringAsFixed(5)})';
    }

    try {
      if (UserSession.loggedInEmail == null) {
        await UserSession.loadSession();
      }

      final res = await http.post(
        Uri.parse('$baseUrl/api/donor/donate-medicine'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': UserSession.loggedInEmail ?? '',
          'pickup_address': finalAddress,
          'pickup_lat': selectedLocation.latitude,
          'pickup_lng': selectedLocation.longitude,
          'notes': notesController.text.trim(),
          'items': itemsToSend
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

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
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

  Widget _autoValueBox(String text, bool active) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      decoration: BoxDecoration(
        color: AppPalette.mint.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: active ? FontWeight.w600 : FontWeight.normal,
          color: active ? AppPalette.teal : AppPalette.grey,
        ),
      ),
    );
  }

  Widget _inputBox({
    required TextEditingController controller,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    Widget? prefixIcon,
    Widget? suffixIcon,
    ValueChanged<String>? onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppPalette.fieldBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        onChanged: onChanged,
        decoration: InputDecoration(
          prefixIcon: prefixIcon,
          suffixIcon: suffixIcon,
          hintText: hint,
          hintStyle: const TextStyle(color: AppPalette.grey, fontSize: 14),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
    );
  }

  Widget _zoomBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppPalette.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
        ),
        child: Icon(icon, size: 18, color: AppPalette.black),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matchingMeds = _getMatchingMedicines(medicineSearchController.text);

    return Scaffold(
      backgroundColor: AppPalette.white,
      appBar: AppBar(
        title: const Text('Donate Medicine'),
        backgroundColor: AppPalette.white,
        foregroundColor: AppPalette.black,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionLabel('Category Filter'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: filterCategories.map((cat) {
                final active = selectedCategoryFilter == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: active,
                  selectedColor: AppPalette.teal,
                  labelStyle: TextStyle(
                    color: active ? AppPalette.white : AppPalette.black,
                  ),
                  onSelected: (_) =>
                      setState(() => selectedCategoryFilter = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            _sectionLabel('Search & Select Medicine *'),
            _inputBox(
              controller: medicineSearchController,
              hint: isLoadingMedicines
                  ? 'Loading medicines...'
                  : 'Type medicine name or generic formula...',
              prefixIcon: const Icon(Icons.search, color: AppPalette.grey),
              suffixIcon: medicineSearchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: AppPalette.grey),
                      onPressed: () {
                        setState(() {
                          medicineSearchController.clear();
                          selectedMedicine = null;
                        });
                      },
                    )
                  : null,
              onChanged: (_) => setState(() {
                selectedMedicine = null;
              }),
            ),

            if (!isLoadingMedicines && selectedMedicine == null)
              Container(
                margin: const EdgeInsets.only(top: 6),
                constraints: const BoxConstraints(maxHeight: 190),
                decoration: BoxDecoration(
                  color: AppPalette.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppPalette.teal.withValues(alpha: 0.25),
                  ),
                ),
                child: matchingMeds.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'No matching medicine found.',
                          style: TextStyle(color: AppPalette.grey),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: matchingMeds.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final med = matchingMeds[idx];
                          return ListTile(
                            dense: true,
                            title: Text(
                              med.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              'Formula: ${med.genericName} • ${med.medicineType}',
                            ),
                            onTap: () {
                              setState(() {
                                selectedMedicine = med;
                                medicineSearchController.text = med.name;
                              });
                            },
                          );
                        },
                      ),
              ),
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Formula (Generic Name)'),
                      _autoValueBox(
                        selectedMedicine?.genericName ?? 'Auto-filled',
                        selectedMedicine != null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Category (From DB)'),
                      _autoValueBox(
                        selectedMedicine?.medicineType ?? 'Auto-filled',
                        selectedMedicine != null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Quantity (min 3) *'),
                      _inputBox(
                        controller: quantityController,
                        hint: 'e.g. 10',
                        keyboardType: TextInputType.number,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Expiry Date *'),
                      InkWell(
                        onTap: pickExpiryDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 15,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.fieldBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            selectedExpiryDate != null
                                ? formatDate(selectedExpiryDate!)
                                : 'Pick date',
                            style: TextStyle(
                              color: selectedExpiryDate != null
                                  ? AppPalette.black
                                  : AppPalette.grey,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: addMedicineToCart,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Add Medicine to Donation List'),
            ),
            const SizedBox(height: 12),

            if (cartItems.isNotEmpty) ...[
              _sectionLabel('Added Medicines (${cartItems.length})'),
              ...cartItems.asMap().entries.map((entry) {
                final idx = entry.key;
                final item = entry.value;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text('${item.medicine.name} (${item.category})'),
                    subtitle: Text(
                      'Formula: ${item.medicine.genericName}\nQty: ${item.quantity} | Exp: ${item.expiryDate}',
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Remove medicine',
                      onPressed: () => setState(() => cartItems.removeAt(idx)),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 12),
            ],

            _sectionLabel('Pickup Address Option'),
            RadioListTile<bool>(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use Saved Profile Address (from Signup)'),
              subtitle: Text(
                savedAddress.isNotEmpty
                    ? savedAddress
                    : (savedLat != null && savedLng != null
                          ? 'Lat: ${savedLat!.toStringAsFixed(5)}, Lng: ${savedLng!.toStringAsFixed(5)}'
                          : 'No saved address on profile yet'),
              ),
              value: true,
              groupValue: useSavedAddress,
              onChanged: (_) => _toggleAddressMode(true),
            ),
            RadioListTile<bool>(
              contentPadding: EdgeInsets.zero,
              title: const Text('Select New Location on Map'),
              value: false,
              groupValue: useSavedAddress,
              onChanged: (_) => _toggleAddressMode(false),
            ),

            if (!useSavedAddress) ...[
              _inputBox(
                controller: customAddressController,
                hint: 'House / Street / Pickup Address details',
              ),
              const SizedBox(height: 10),
            ],

            SizedBox(
              height: 210,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: mapController,
                      options: MapOptions(
                        initialCenter: selectedLocation,
                        initialZoom: 14.0,
                        minZoom: 3.0,
                        maxZoom: 18.0,
                        onTap: (_, point) async {
                          if (!useSavedAddress) {
                            setState(() => selectedLocation = point);
                            final addr = await _reverseGeocodeEnglish(
                              point.latitude,
                              point.longitude,
                            );
                            if (mounted && addr.isNotEmpty) {
                              setState(() {
                                customAddressController.text = addr;
                              });
                            }
                          }
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.donatemedicines.app',
                          errorTileCallback: (tile, error, stackTrace) {
                            debugPrint('Map tile error: $error');
                          },
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: selectedLocation,
                              width: 40,
                              height: 40,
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
                          _zoomBtn(Icons.add, () {
                            mapController.move(
                              mapController.camera.center,
                              mapController.camera.zoom + 1,
                            );
                          }),
                          const SizedBox(height: 6),
                          _zoomBtn(Icons.remove, () {
                            mapController.move(
                              mapController.camera.center,
                              mapController.camera.zoom - 1,
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppPalette.mint.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Saved Coordinates — Latitude: ${selectedLocation.latitude.toStringAsFixed(6)}, '
                'Longitude: ${selectedLocation.longitude.toStringAsFixed(6)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppPalette.teal,
                ),
              ),
            ),
            const SizedBox(height: 14),

            _sectionLabel('Notes (Optional)'),
            _inputBox(
              controller: notesController,
              hint: 'Additional instructions...',
              maxLines: 2,
            ),
            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: isSubmitting ? null : submitDonation,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.teal,
                foregroundColor: AppPalette.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
              child: isSubmitting
                  ? const CircularProgressIndicator(color: AppPalette.white)
                  : Text(
                      cartItems.isNotEmpty
                          ? 'Confirm Donation (${cartItems.length} Medicine${cartItems.length > 1 ? 's' : ''})'
                          : 'Confirm Donation',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
