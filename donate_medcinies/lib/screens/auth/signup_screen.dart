// lib/screens/auth/signup_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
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
  bool hidePassword = true;

  double? lat;
  double? lng;
  String? pickedAddress;
  String? pickedCityValidated;
  String? pickedProvinceValidated;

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

  void _clearPickedLocation() {
    lat = null;
    lng = null;
    pickedAddress = null;
    pickedCityValidated = null;
    pickedProvinceValidated = null;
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

  String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll('district', '')
        .replaceAll('tehsil', '')
        .replaceAll('division', '')
        .replaceAll('city', '')
        .replaceAll('province', '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _matchesLocation({
    required String targetCity,
    required String targetProvince,
    required String displayName,
    Map? addressDetails,
  }) {
    final normTargetCity = _normalize(targetCity);
    final normTargetProv = _normalize(targetProvince);
    if (normTargetCity.isEmpty) return false;

    final addr = addressDetails ?? {};
    final candidateCityFields = [
      addr['city'],
      addr['town'],
      addr['village'],
      addr['municipality'],
      addr['county'],
      addr['state_district'],
      addr['suburb'],
    ].map((e) => _normalize((e ?? '').toString())).where((s) => s.isNotEmpty);

    final normDisplay = _normalize(displayName);

    final cityMatched =
        candidateCityFields.any(
          (c) =>
              c == normTargetCity ||
              c.contains(normTargetCity) ||
              normTargetCity.contains(c),
        ) ||
        normDisplay.contains(normTargetCity);

    if (!cityMatched) return false;

    if (normTargetProv.isEmpty) return true;

    final rawState = _normalize((addr['state'] ?? '').toString());
    final isIslamabad =
        normTargetCity == 'islamabad' || normTargetProv.contains('islamabad');
    if (!isIslamabad && rawState.isNotEmpty) {
      final provMatched =
          rawState == normTargetProv ||
          rawState.contains(normTargetProv) ||
          normTargetProv.contains(rawState) ||
          normDisplay.contains(normTargetProv);
      if (!provMatched) return false;
    }

    return true;
  }

  // FIX 1: return type now has <Map<String, dynamic>>
  Future<Map<String, dynamic>> _reverseGeocodeDetails(
    double latitude,
    double longitude,
  ) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&addressdetails=1&lat=$latitude&lon=$longitude&accept-language=en',
      );
      final res = await http
          .get(
            uri,
            headers: {
              'User-Agent': 'DonateMedicinesApp/1.0',
              'Accept-Language': 'en',
            },
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final display = (data['display_name'] ?? '').toString().trim();
        final addr = data['address'] is Map
            ? Map<String, dynamic>.from(data['address'])
            : <String, dynamic>{};
        return {'display_name': display, 'address': addr};
      }
    } catch (_) {}
    return {'display_name': '', 'address': <String, dynamic>{}};
  }

  Future<LatLng?> _geocodeSelectedCity(
    String targetCity,
    String targetProvince,
  ) async {
    try {
      final q = Uri.encodeComponent('$targetCity, $targetProvince, Pakistan');
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=json&limit=1&accept-language=en&q=$q',
      );
      final res = await http.get(
        uri,
        headers: {
          'User-Agent': 'DonateMedicinesApp/1.0',
          'Accept-Language': 'en',
        },
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        if (list.isNotEmpty) {
          final fLat = double.tryParse('${list.first['lat']}');
          final fLng = double.tryParse('${list.first['lon']}');
          if (fLat != null && fLng != null) {
            return LatLng(fLat, fLng);
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> useCurrentAddress() async {
    if (selectedCity.isEmpty || province.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select province and city first.')),
      );
      return;
    }

    setState(() => fetchingCurrentAddress = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please turn on device Location / GPS.'),
          ),
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location permission denied.')),
        );
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location permission permanently denied. Enable it in App Settings.',
            ),
          ),
        );
        await Geolocator.openAppSettings();
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 20),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }

      if (pos == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not fetch current location. Please pick from map.',
            ),
          ),
        );
        return;
      }

      final currentLat = pos.latitude;
      final currentLng = pos.longitude;

      final geo = await _reverseGeocodeDetails(currentLat, currentLng);
      if (!mounted) return;

      final reverseDisplay = (geo['display_name'] ?? '').toString().trim();
      final reverseAddr = Map<String, dynamic>.from(geo['address'] ?? {});

      if (reverseDisplay.isNotEmpty) {
        final isMatch = _matchesLocation(
          targetCity: selectedCity,
          targetProvince: province,
          displayName: reverseDisplay,
          addressDetails: reverseAddr,
        );

        if (!isMatch) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: Colors.red,
              content: Text(
                "Selected city and current GPS location don't match",
              ),
            ),
          );
          return;
        }
      }

      setState(() {
        lat = currentLat;
        lng = currentLng;
        pickedAddress = reverseDisplay.isNotEmpty
            ? reverseDisplay
            : '$selectedCity, $province';
        pickedCityValidated = selectedCity;
        pickedProvinceValidated = province;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Location error: $e')));
    } finally {
      if (mounted) setState(() => fetchingCurrentAddress = false);
    }
  }

  Future<void> pickMapLocation() async {
    if (selectedCity.isEmpty || province.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select province and city first.')),
      );
      return;
    }

    LatLng initialCenter;
    if (lat != null &&
        lng != null &&
        pickedCityValidated == selectedCity &&
        pickedProvinceValidated == province) {
      initialCenter = LatLng(lat!, lng!);
    } else {
      final cityCenter = await _geocodeSelectedCity(selectedCity, province);
      initialCenter = cityCenter ?? const LatLng(33.6844, 73.0479);
    }

    if (!mounted) return;

    double tempLat = initialCenter.latitude;
    double tempLng = initialCenter.longitude;
    bool checkingPin = false;
    String? dialogError;

    final mapController = MapController();
    final latCtrl = TextEditingController(text: tempLat.toStringAsFixed(6));
    final lngCtrl = TextEditingController(text: tempLng.toStringAsFixed(6));
    final searchCtrl = TextEditingController();

    // FIX 2: showDialog now has <Map<String, dynamic>>
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void syncFromCoords(double nextLat, double nextLng, {double? zoom}) {
            tempLat = nextLat;
            tempLng = nextLng;
            dialogError = null;
            latCtrl.text = nextLat.toStringAsFixed(6);
            lngCtrl.text = nextLng.toStringAsFixed(6);
            mapController.move(
              LatLng(nextLat, nextLng),
              zoom ?? mapController.camera.zoom,
            );
            setDialogState(() {});
          }

          return AlertDialog(
            title: Text('Pick Location in $selectedCity, $province'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          decoration: InputDecoration(
                            labelText: 'Search Area in $selectedCity',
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
                              'https://nominatim.openstreetmap.org/search?format=json&limit=1&accept-language=en&q=${Uri.encodeComponent('$query, $selectedCity, $province, Pakistan')}',
                            );
                            final res = await http.get(
                              uri,
                              headers: {
                                'User-Agent': 'DonateMedicinesApp/1.0',
                                'Accept-Language': 'en',
                              },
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
                                  syncFromCoords(fLat, fLng, zoom: 14);
                                }
                              }
                            }
                          } catch (_) {}
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 270,
                    height: 210,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: FlutterMap(
                        mapController: mapController,
                        options: MapOptions(
                          initialCenter: LatLng(tempLat, tempLng),
                          initialZoom: 13,
                          onTap: (_, point) {
                            syncFromCoords(point.latitude, point.longitude);
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName:
                                'com.example.donate_medcinies',
                          ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: LatLng(tempLat, tempLng),
                                width: 40,
                                height: 40,
                                child: const Icon(
                                  Icons.location_pin,
                                  color: Colors.red,
                                  size: 36,
                                ),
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
                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        dialogError!,
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: checkingPin ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: checkingPin
                    ? null
                    : () async {
                        final parsedLat = double.tryParse(latCtrl.text.trim());
                        final parsedLng = double.tryParse(lngCtrl.text.trim());
                        if (parsedLat == null || parsedLng == null) {
                          setDialogState(() {
                            dialogError = 'Enter valid latitude and longitude.';
                          });
                          return;
                        }

                        setDialogState(() {
                          checkingPin = true;
                          dialogError = null;
                        });

                        final geo = await _reverseGeocodeDetails(
                          parsedLat,
                          parsedLng,
                        );
                        final display = (geo['display_name'] ?? '')
                            .toString()
                            .trim();
                        final addrDetails = Map<String, dynamic>.from(
                          geo['address'] ?? {},
                        );

                        final isMatch = _matchesLocation(
                          targetCity: selectedCity,
                          targetProvince: province,
                          displayName: display,
                          addressDetails: addrDetails,
                        );

                        if (!ctx.mounted) return;

                        if (!isMatch) {
                          setDialogState(() {
                            checkingPin = false;
                            dialogError =
                                "Selected city and selected map address don't match";
                          });
                          return;
                        }

                        Navigator.pop(ctx, {
                          'lat': parsedLat,
                          'lng': parsedLng,
                          'address': display.isNotEmpty
                              ? display
                              : '$selectedCity, $province',
                        });
                      },
                child: checkingPin
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Confirm Pin'),
              ),
            ],
          );
        },
      ),
    );

    latCtrl.dispose();
    lngCtrl.dispose();
    searchCtrl.dispose();

    if (result != null && mounted) {
      setState(() {
        lat = result['lat'] as double;
        lng = result['lng'] as double;
        pickedAddress = result['address'] as String;
        pickedCityValidated = selectedCity;
        pickedProvinceValidated = province;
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

    if (needsLocation) {
      if (address.isEmpty || lat == null || lng == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please pick location from map or use current address!',
            ),
          ),
        );
        return;
      }

      if (pickedCityValidated != selectedCity ||
          pickedProvinceValidated != province) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.red,
            content: Text("Selected city and selected map address don't match"),
          ),
        );
        return;
      }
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
    Widget? suffixIcon,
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
          suffixIcon: suffixIcon,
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
                            _clearPickedLocation();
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
                          (v) => setState(() {
                            city = v!;
                            _clearPickedLocation();
                          }),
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
            _field(
              'Password',
              passwordController,
              obscure: hidePassword,
              suffixIcon: IconButton(
                icon: Icon(
                  hidePassword ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => hidePassword = !hidePassword),
              ),
            ),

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
