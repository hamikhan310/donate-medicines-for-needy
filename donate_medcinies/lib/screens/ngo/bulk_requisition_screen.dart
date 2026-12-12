// lib/screens/ngo/bulk_requisition_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../theme_colors.dart';
import '../../session.dart';
import 'request_sent_screen.dart';
import '../../config.dart';

class BulkRequisitionScreen extends StatefulWidget {
  const BulkRequisitionScreen({super.key});

  @override
  State<BulkRequisitionScreen> createState() => _BulkRequisitionScreenState();
}

class _BulkRequisitionScreenState extends State<BulkRequisitionScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  List<dynamic> availableMedicines = [];
  List<dynamic> requisitionItems = [];

  String ngoEmail = '';
  String ngoName = 'NGO';

  bool isLoadingMeds = true;
  bool isSubmitting = false;
  bool isResolvingAddress = false;
  bool isFetchingLiveLocation = false;

  final List<String> units = ['units', 'strips', 'boxes', 'bottles'];

  final reasonController = TextEditingController();
  final MapController _mapController = MapController();

  // Saved signup location from NGO profile
  String savedAddress = '';
  String savedCity = 'Lahore';
  LatLng? savedLatLng;

  // Active delivery location
  bool useSavedAddress = true;
  LatLng? pickedLatLng;
  String? pickedAddress;

  @override
  void initState() {
    super.initState();
    _initUserAndData();
  }

  @override
  void dispose() {
    reasonController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _initUserAndData() async {
    if (UserSession.loggedInEmail == null ||
        UserSession.loggedInEmail!.isEmpty) {
      await UserSession.loadSession();
    }
    ngoEmail = (UserSession.loggedInEmail ?? '').trim();
    if (ngoEmail.contains('@')) {
      ngoName = ngoEmail.split('@')[0];
    }
    await Future.wait([_fetchMedicines(), _fetchSavedLocation()]);
  }

  Future<void> _fetchMedicines() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/donor/medicines'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['success'] == true && mounted) {
          setState(() {
            availableMedicines = List<dynamic>.from(data['medicines'] ?? []);
            isLoadingMeds = false;
          });
          return;
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        availableMedicines = [
          {
            'medicine_id': 1,
            'name': 'Panadol 500mg',
            'generic_name': 'Paracetamol',
            'medicine_type': 'Tablet',
          },
          {
            'medicine_id': 2,
            'name': 'Vitamin D3',
            'generic_name': 'Cholecalciferol',
            'medicine_type': 'Capsule',
          },
          {
            'medicine_id': 3,
            'name': 'ORS Sachets',
            'generic_name': 'Oral Rehydration Salts',
            'medicine_type': 'Sachet',
          },
          {
            'medicine_id': 4,
            'name': 'Amoxicillin 250mg',
            'generic_name': 'Amoxicillin',
            'medicine_type': 'Capsule',
          },
          {
            'medicine_id': 5,
            'name': 'Metformin 500mg',
            'generic_name': 'Metformin HCl',
            'medicine_type': 'Tablet',
          },
        ];
        isLoadingMeds = false;
      });
    }
  }

  Future<void> _fetchSavedLocation() async {
    if (ngoEmail.isEmpty) return;
    try {
      final email = Uri.encodeComponent(ngoEmail);
      final res = await http.get(
        Uri.parse('$baseUrl/api/ngo/saved-location?email=$email'),
      );
      if (res.statusCode == 200 && mounted) {
        final data = jsonDecode(res.body);
        if (data['success'] == true) {
          final addr = (data['address'] ?? '').toString().trim();
          final city = (data['city_name'] ?? 'Lahore').toString().trim();
          final fetchedName = (data['full_name'] ?? data['ngo_name'] ?? '')
              .toString()
              .trim();
          final lat = double.tryParse('${data['latitude'] ?? ''}');
          final lng = double.tryParse('${data['longitude'] ?? ''}');

          setState(() {
            if (fetchedName.isNotEmpty) ngoName = fetchedName;
            savedAddress = addr;
            if (city.isNotEmpty) savedCity = city;
            if (lat != null && lng != null) {
              savedLatLng = LatLng(lat, lng);
            }
            if (addr.isNotEmpty && savedLatLng != null) {
              useSavedAddress = true;
              pickedAddress = addr;
              pickedLatLng = savedLatLng;
            }
          });
        }
      }
    } catch (_) {}
  }

  void _applySavedAddress() {
    if (savedAddress.isEmpty || savedLatLng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No saved signup address found. Please pick live/map address.',
          ),
        ),
      );
      return;
    }
    setState(() {
      useSavedAddress = true;
      pickedAddress = savedAddress;
      pickedLatLng = savedLatLng;
    });
    _mapController.move(savedLatLng!, 14.0);
  }

  Future<String> _reverseGeocode(double latitude, double longitude) async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=$latitude&lon=$longitude&accept-language=en',
      );
      final res = await http.get(
        url,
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
        liveAddr = await _reverseGeocode(liveLat, liveLng);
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

    final display = await _reverseGeocode(point.latitude, point.longitude);
    if (mounted) {
      setState(() {
        pickedAddress = display;
        isResolvingAddress = false;
      });
    }
  }

  void _openSearchMedicineSheet() {
    if (availableMedicines.isEmpty) return;

    final searchCtrl = TextEditingController();
    Map<String, dynamic>? selectedMed;
    String chosenUnit = 'units';
    final qtyCtrl = TextEditingController(text: '10');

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
            final filtered = availableMedicines.where((m) {
              final name = (m['name'] ?? '').toString().toLowerCase();
              final formula = (m['generic_name'] ?? '')
                  .toString()
                  .toLowerCase();
              final type = (m['medicine_type'] ?? '').toString().toLowerCase();
              return query.isEmpty ||
                  name.contains(query) ||
                  formula.contains(query) ||
                  type.contains(query);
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
                    constraints: const BoxConstraints(maxHeight: 200),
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
                              final med = Map<String, dynamic>.from(
                                filtered[index],
                              );
                              final isSelected =
                                  selectedMed != null &&
                                  selectedMed!['medicine_id'] ==
                                      med['medicine_id'] &&
                                  selectedMed!['name'] == med['name'];

                              return ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                tileColor: isSelected
                                    ? AppPalette.mint.withValues(alpha: 0.45)
                                    : null,
                                title: Text(
                                  (med['name'] ?? 'Medicine').toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${med['generic_name'] ?? 'N/A'} • ${med['medicine_type'] ?? 'Other'}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: isSelected
                                    ? const Icon(
                                        Icons.check_circle,
                                        color: AppPalette.teal,
                                      )
                                    : null,
                                onTap: () {
                                  setModalState(() => selectedMed = med);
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
                          decoration: const InputDecoration(
                            labelText: 'Quantity',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: chosenUnit,
                          decoration: const InputDecoration(
                            labelText: 'Unit',
                            border: OutlineInputBorder(),
                          ),
                          items: units
                              .map(
                                (u) =>
                                    DropdownMenuItem(value: u, child: Text(u)),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => chosenUnit = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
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
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Please select a medicine from the list.',
                            ),
                          ),
                        );
                        return;
                      }
                      final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                      if (qty <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Enter a valid quantity (> 0).'),
                          ),
                        );
                        return;
                      }
                      setState(() {
                        requisitionItems.add({
                          'medicine_id': selectedMed!['medicine_id'],
                          'medicine_name': (selectedMed!['name'] ?? 'Medicine')
                              .toString(),
                          'category_name':
                              (selectedMed!['medicine_type'] ?? 'Other')
                                  .toString(),
                          'quantity': qty,
                          'unit': chosenUnit,
                        });
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text(
                      'Add to Requisition',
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

  Future<void> _submitRequisition() async {
    final reasonText = reasonController.text.trim();

    if (requisitionItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one medicine.')),
      );
      return;
    }

    if (reasonText.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Reason is mandatory.')));
      return;
    }

    if (pickedLatLng == null || (pickedAddress ?? '').trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please use saved NGO address or pick live/map location.',
          ),
        ),
      );
      return;
    }

    setState(() => isSubmitting = true);
    final medsSummary = requisitionItems
        .map((i) => '${i['medicine_name']} (${i['quantity']} ${i['unit']})')
        .join(', ');

    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/ngo/requisition'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': ngoEmail,
          'ngo_name': ngoName,
          'items': requisitionItems,
          'medicines_summary': medsSummary,
          'reason': reasonText,
          'delivery_address': pickedAddress,
          'latitude': pickedLatLng!.latitude,
          'longitude': pickedLatLng!.longitude,
        }),
      );

      Map createdOrder = {
        'order_code': '#NGO205',
        'ngo_name': ngoName,
        'city': savedCity,
        'medicines_summary': medsSummary,
        'reason': reasonText,
        'delivery_address': pickedAddress,
        'latitude': pickedLatLng!.latitude,
        'longitude': pickedLatLng!.longitude,
        'status': 'Packed',
      };

      if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
        final data = jsonDecode(res.body);
        if (data['order'] != null) {
          createdOrder = Map.from(data['order']);
        }
      }

      if (!mounted) return;
      setState(() => isSubmitting = false);

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RequestSentScreen(
            city: (createdOrder['city'] ?? savedCity).toString(),
            order: createdOrder,
          ),
        ),
      );

      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context, true);
      } else if (mounted) {
        setState(() {
          requisitionItems.clear();
          reasonController.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isSubmitting = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error submitting request: $e')));
      }
    }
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
              // Header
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
                    'Bulk Requisition',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.black,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Search & Add Medicines *
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _label('Medicines *'),
                  TextButton.icon(
                    onPressed: isLoadingMeds ? null : _openSearchMedicineSheet,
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
                onTap: isLoadingMeds ? null : _openSearchMedicineSheet,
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
                  child: const Row(
                    children: [
                      Icon(Icons.search, color: AppPalette.grey, size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Search medicine by name or formula...',
                          style: TextStyle(
                            fontSize: 14.5,
                            color: AppPalette.grey,
                          ),
                        ),
                      ),
                      Icon(Icons.add_circle_outline, color: AppPalette.teal),
                    ],
                  ),
                ),
              ),
              if (requisitionItems.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (int i = 0; i < requisitionItems.length; i++)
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
                                '${requisitionItems[i]['medicine_name']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppPalette.black,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${requisitionItems[i]['category_name']} • ${requisitionItems[i]['quantity']} ${requisitionItems[i]['unit']}',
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
                            setState(() => requisitionItems.removeAt(i));
                          },
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 18),

              // Reason * (Mandatory in place of Notes)
              _label('Reason *'),
              Container(
                decoration: BoxDecoration(
                  color: AppPalette.fieldBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TextField(
                  controller: reasonController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Why are these medicines required? (Mandatory)',
                    hintStyle: TextStyle(color: AppPalette.grey, fontSize: 14),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Delivery Location Choice: Saved NGO Signup Address OR Live / Map Address
              _label('Delivery Location *'),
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
                      label: const Text('Saved NGO Address'),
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

              // Interactive Map Picker (Tap anywhere to pin custom live location)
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

              // Selected Address Display Box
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
                                  'Choose Saved NGO Address, Live Address, or tap on the map.'),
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
              const SizedBox(height: 20),

              // Mint Info Banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppPalette.mint.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Free service: NGOs pay no fees. If your city is short on stock, we check substitutes and other warehouses.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: AppPalette.teal,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // Submit Requisition Button
              InkWell(
                onTap: isSubmitting ? null : _submitRequisition,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: isSubmitting ? AppPalette.grey : AppPalette.teal,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      isSubmitting ? 'Submitting...' : 'Submit Requisition',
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
