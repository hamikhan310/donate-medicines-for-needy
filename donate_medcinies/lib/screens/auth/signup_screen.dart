// lib/screens/auth/signup_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../theme_colors.dart';
import '../../config.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final String baseUrl = ApiConfig.baseUrl;
  static final RegExp _gmailRegex = RegExp(r'^[a-zA-Z0-9._]+@gmail\.com$');
  static final RegExp _phoneRegex = RegExp(r'^03\d{9}$');

  String role = 'donor';
  String province = '';
  String city = '';
  bool isLoading = false;
  bool loadingLocations = true;
  bool fetchingCurrentAddress = false;

  double? lat;
  double? lng;
  String? pickedAddress;

  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();
  final recoveryPhraseController = TextEditingController();

  final roles = ['donor', 'ngo', 'rider', 'manager', 'sorter', 'dispatcher'];

  List<String> provinces = [];
  Map<String, List<String>> citiesByProvince = {};

  List<String> get cityList => citiesByProvince[province] ?? [];

  String get selectedCity => cityList.contains(city)
      ? city
      : (cityList.isNotEmpty ? cityList.first : '');

  bool get needsLocation => role == 'donor' || role == 'ngo';

  @override
  void initState() {
    super.initState();
    loadLocations();
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    passwordController.dispose();
    recoveryPhraseController.dispose();
    super.dispose();
  }

  Future<void> loadLocations() async {
    setState(() => loadingLocations = true);
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/locations'));
      if (!mounted) return;
      final data = jsonDecode(res.body);

      if (res.statusCode == 200 && data['success'] == true) {
        final provs = List<String>.from(data['provinces'] ?? []);
        final map = <String, List<String>>{};
        final rawMap = Map<String, dynamic>.from(
          data['cities_by_province'] ?? {},
        );
        rawMap.forEach((k, v) {
          map[k] = List<String>.from(v ?? []);
        });

        setState(() {
          provinces = provs;
          citiesByProvince = map;
          if (provinces.isNotEmpty) {
            province = provinces.first;
            final firstCities = citiesByProvince[province] ?? [];
            city = firstCities.isNotEmpty ? firstCities.first : '';
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Location load error: $e')));
    } finally {
      if (mounted) setState(() => loadingLocations = false);
    }
  }

  Future<String> _reverseGeocode(double latitude, double longitude) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=$latitude&lon=$longitude',
      );
      final res = await http.get(
        uri,
        headers: {'User-Agent': 'DonateMedicinesApp/1.0'},
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final display = (data['display_name'] ?? '').toString().trim();
        if (display.isNotEmpty) return display;
      }
    } catch (_) {}
    return 'Map Location (${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)})';
  }

  Future<void> useCurrentAddress() async {
    setState(() => fetchingCurrentAddress = true);
    try {
      double currentLat = 33.6844;
      double currentLng = 73.0479;
      String resolvedAddress = '';

      try {
        final ipRes = await http.get(Uri.parse('https://ipapi.co/json/'));
        if (ipRes.statusCode == 200) {
          final ipData = jsonDecode(ipRes.body);
          final parsedLat = double.tryParse('${ipData['latitude'] ?? ''}');
          final parsedLng = double.tryParse('${ipData['longitude'] ?? ''}');
          if (parsedLat != null && parsedLng != null) {
            currentLat = parsedLat;
            currentLng = parsedLng;
          }
          final cityPart = (ipData['city'] ?? '').toString().trim();
          final regionPart = (ipData['region'] ?? '').toString().trim();
          final countryPart = (ipData['country_name'] ?? '').toString().trim();
          resolvedAddress = [
            cityPart,
            regionPart,
            countryPart,
          ].where((s) => s.isNotEmpty).join(', ');
        }
      } catch (_) {}

      if (resolvedAddress.isEmpty) {
        resolvedAddress = await _reverseGeocode(currentLat, currentLng);
      }

      if (!mounted) return;
      setState(() {
        lat = currentLat;
        lng = currentLng;
        pickedAddress = resolvedAddress;
      });
    } finally {
      if (mounted) setState(() => fetchingCurrentAddress = false);
    }
  }

  Future<void> pickMapLocation() async {
    double tempLat = lat ?? 33.6844;
    double tempLng = lng ?? 73.0479;
    final latCtrl = TextEditingController(text: tempLat.toStringAsFixed(6));
    final lngCtrl = TextEditingController(text: tempLng.toStringAsFixed(6));
    final searchCtrl = TextEditingController(text: selectedCity);

    final result = await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void syncFromCoords(double nextLat, double nextLng) {
            tempLat = nextLat;
            tempLng = nextLng;
            latCtrl.text = nextLat.toStringAsFixed(6);
            lngCtrl.text = nextLng.toStringAsFixed(6);
            setDialogState(() {});
          }

          return AlertDialog(
            title: Text('Pick Map Location ($selectedCity)'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Search Area / Place',
                            hintText: 'e.g. Saddar, Gulberg',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () async {
                          final query = searchCtrl.text.trim();
                          if (query.isEmpty) return;
                          try {
                            final uri = Uri.parse(
                              'https://nominatim.openstreetmap.org/search?format=json&limit=1&q=${Uri.encodeComponent('$query, $selectedCity')}',
                            );
                            final res = await http.get(
                              uri,
                              headers: {'User-Agent': 'DonateMedicinesApp/1.0'},
                            );
                            if (res.statusCode == 200) {
                              final list = jsonDecode(res.body) as List;
                              if (list.isNotEmpty) {
                                final fLat = double.tryParse(
                                  '${list.first['lat']}',
                                );
                                final fLng = double.tryParse(
                                  '${list.first['lon']}',
                                );
                                if (fLat != null && fLng != null) {
                                  syncFromCoords(fLat, fLng);
                                }
                              }
                            }
                          } catch (_) {}
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTapDown: (details) {
                      const boxWidth = 240.0;
                      const boxHeight = 150.0;
                      final dx = details.localPosition.dx.clamp(0.0, boxWidth);
                      final dy = details.localPosition.dy.clamp(0.0, boxHeight);
                      final normX = (dx / boxWidth) - 0.5;
                      final normY = 0.5 - (dy / boxHeight);
                      syncFromCoords(
                        tempLat + (normY * 0.1),
                        tempLng + (normX * 0.1),
                      );
                    },
                    child: Container(
                      width: 240,
                      height: 150,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6F2EF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppPalette.loginTeal),
                      ),
                      child: const Stack(
                        alignment: Alignment.center,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.location_pin,
                                color: Colors.red,
                                size: 32,
                              ),
                              Text(
                                'Tap map area to adjust pin',
                                style: TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: latCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Latitude'),
                  ),
                  TextField(
                    controller: lngCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Longitude'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final parsedLat = double.tryParse(latCtrl.text.trim());
                  final parsedLng = double.tryParse(lngCtrl.text.trim());
                  if (parsedLat != null && parsedLng != null) {
                    final addr = await _reverseGeocode(parsedLat, parsedLng);
                    if (ctx.mounted) {
                      Navigator.pop(ctx, {
                        'lat': parsedLat,
                        'lng': parsedLng,
                        'address': addr,
                      });
                    }
                  }
                },
                child: const Text('Confirm Pin'),
              ),
            ],
          );
        },
      ),
    );

    if (result != null && mounted) {
      setState(() {
        lat = result['lat'] as double;
        lng = result['lng'] as double;
        pickedAddress = result['address'] as String;
      });
    }
  }

  Future<void> signup() async {
    final fullName = nameController.text.trim();
    final email = emailController.text.trim();
    final phone = phoneController.text.trim();
    final password = passwordController.text;
    final recoveryPhrase = recoveryPhraseController.text.trim();
    final address = (pickedAddress ?? '').trim();

    if (fullName.isEmpty ||
        email.isEmpty ||
        phone.isEmpty ||
        password.isEmpty ||
        recoveryPhrase.isEmpty ||
        province.isEmpty ||
        selectedCity.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please fill all fields!')));
      return;
    }

    if (!_gmailRegex.hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a valid Gmail address (letters, numbers, _ or . before @gmail.com).',
          ),
        ),
      );
      return;
    }

    if (!_phoneRegex.hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Phone number must be 11 digits and start with 03.'),
        ),
      );
      return;
    }

    if (needsLocation && (address.isEmpty || lat == null || lng == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please pick location from map or use current address!',
          ),
        ),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/signup'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'full_name': fullName,
          'email': email,
          'phone_number': phone,
          'password': password,
          'recovery_phrase': recoveryPhrase,
          'role_name': role,
          'province_name': province,
          'city_name': selectedCity,
          'address': address.isNotEmpty ? address : null,
          'latitude': lat,
          'longitude': lng,
        }),
      );

      if (!mounted) return;
      final data = jsonDecode(res.body);

      if (res.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Signup successful!')));
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(data['message'] ?? 'Signup failed!')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Widget _field(
    String hint,
    TextEditingController ctrl, {
    bool obscure = false,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppPalette.fieldBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextFormField(
        controller: ctrl,
        obscureText: obscure,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        decoration: InputDecoration(
          hintText: hint,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
    );
  }

  Widget _dropdown(
    List<String> items,
    String value,
    ValueChanged<String?> onChanged,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppPalette.fieldBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: items.contains(value)
              ? value
              : (items.isNotEmpty ? items.first : null),
          isExpanded: true,
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Role'),
            const SizedBox(height: 6),
            _dropdown(roles, role, (v) => setState(() => role = v!)),
            const SizedBox(height: 12),

            const Text('Full Name'),
            const SizedBox(height: 6),
            _field('Full Name', nameController),

            if (loadingLocations)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Province'),
                        const SizedBox(height: 6),
                        _dropdown(provinces, province, (v) {
                          setState(() {
                            province = v!;
                            final list = citiesByProvince[province] ?? [];
                            city = list.isNotEmpty ? list.first : '';
                          });
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('City'),
                        const SizedBox(height: 6),
                        _dropdown(
                          cityList,
                          selectedCity,
                          (v) => setState(() => city = v!),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),

            if (needsLocation) ...[
              Text(role == 'ngo' ? 'NGO Location' : 'Donor Location'),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: pickMapLocation,
                      icon: const Icon(Icons.map),
                      label: const Text('Pick from Map'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: fetchingCurrentAddress
                          ? null
                          : useCurrentAddress,
                      icon: fetchingCurrentAddress
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                      label: const Text('Current Address'),
                    ),
                  ),
                ],
              ),
              if (pickedAddress != null || (lat != null && lng != null)) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.fieldBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (pickedAddress != null)
                        Text(
                          pickedAddress!,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      if (lat != null && lng != null)
                        Text(
                          'Coords: ${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ],

            const Text('Email'),
            const SizedBox(height: 6),
            _field(
              'example_1.name@gmail.com',
              emailController,
              keyboardType: TextInputType.emailAddress,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9._@]')),
              ],
            ),

            const Text('Phone'),
            const SizedBox(height: 6),
            _field(
              '03XXXXXXXXX',
              phoneController,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ],
            ),

            const Text('Password'),
            const SizedBox(height: 6),
            _field('Password', passwordController, obscure: true),

            const Text('Recovery Phrase'),
            const SizedBox(height: 6),
            _field('Recovery Phrase', recoveryPhraseController),

            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: isLoading ? null : signup,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.loginTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text('Sign Up'),
            ),
          ],
        ),
      ),
    );
  }
}
