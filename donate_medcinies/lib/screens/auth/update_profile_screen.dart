import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config.dart';
import '../../session.dart';
import '../../theme_colors.dart';

class UpdateProfileScreen extends StatefulWidget {
  const UpdateProfileScreen({super.key});

  @override
  State<UpdateProfileScreen> createState() => _UpdateProfileScreenState();
}

class _UpdateProfileScreenState extends State<UpdateProfileScreen> {
  final String baseUrl = ApiConfig.baseUrl;

  final RegExp _gmailRegex = RegExp(r'^[a-zA-Z0-9._]+@gmail\.com$');
  final RegExp _phoneRegex = RegExp(r'^03\d{9}$');

  String currentEmail = '';
  String role = 'donor';
  String province = '';
  String city = '';

  String originalName = '';
  String originalPhone = '';
  String originalAddress = '';
  double? originalLat;
  double? originalLng;

  bool isLoading = true;
  bool isSaving = false;
  bool loadingLocations = true;
  bool fetchingAddress = false;
  bool hidePassword = true;

  double? lat;
  double? lng;

  String? pickedAddress;
  String? pickedCity;
  String? pickedProvince;

  String vehicleType = 'Motorbike';
  String availabilitySlot = 'Morning';
  bool isAvailable = true;

  final nameCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final passwordCtrl = TextEditingController();
  final ngoRegCtrl = TextEditingController();
  final vehicleNoCtrl = TextEditingController();

  final List<String> vehicleTypes = ['Motorbike', 'Car', 'Van'];
  final List<String> slots = ['Morning', 'Afternoon', 'Evening', 'Full Day'];

  List<String> provinces = [];
  Map<String, List<String>> citiesByProvince = {};

  List<String> get cityList => citiesByProvince[province] ?? [];

  String get selectedCity => cityList.contains(city)
      ? city
      : (cityList.isNotEmpty ? cityList.first : '');

  bool get isManager => role == 'manager' || role == 'warehouse manager';

  bool get needsLocation => role == 'donor' || role == 'ngo';

  @override
  void initState() {
    super.initState();
    loadData();
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();
    passwordCtrl.dispose();
    ngoRegCtrl.dispose();
    vehicleNoCtrl.dispose();
    super.dispose();
  }

  void clearLocation() {
    lat = null;
    lng = null;
    pickedAddress = null;
    pickedCity = null;
    pickedProvince = null;
  }

  Future<void> loadData() async {
    setState(() {
      isLoading = true;
      loadingLocations = true;
    });

    await UserSession.loadSession();
    final prefs = await SharedPreferences.getInstance();

    currentEmail =
        (UserSession.loggedInEmail ??
                prefs.getString('email') ??
                prefs.getString('user_email') ??
                prefs.getString('loggedInEmail') ??
                '')
            .trim();

    await loadLocations();

    if (currentEmail.isNotEmpty) {
      await loadProfile(currentEmail);
    }

    if (mounted) {
      setState(() {
        isLoading = false;
        loadingLocations = false;
      });
    }
  }

  Future<void> loadLocations() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/locations'));
      final data = jsonDecode(res.body);

      if (res.statusCode == 200 && data['success'] == true) {
        final provs = List<String>.from(data['provinces'] ?? []);
        final map = <String, List<String>>{};
        final rawMap = Map<String, dynamic>.from(
          data['cities_by_province'] ?? {},
        );

        rawMap.forEach((key, value) {
          map[key] = List<String>.from(value ?? []);
        });

        if (mounted) {
          setState(() {
            provinces = provs;
            citiesByProvince = map;

            if (province.isEmpty && provs.isNotEmpty) {
              province = provs.first;
            }

            final list = citiesByProvince[province] ?? [];
            if ((city.isEmpty || !list.contains(city)) && list.isNotEmpty) {
              city = list.first;
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Location load error: $e')));
      }
    }
  }

  Future<void> loadProfile(String email) async {
    try {
      final res = await http.get(
        Uri.parse(
          '$baseUrl/api/profile/details?email=${Uri.encodeComponent(email)}',
        ),
      );

      if (mounted && res.statusCode == 200 && res.body.trim().startsWith('{')) {
        final data = jsonDecode(res.body);

        if (data['success'] == true && data['user'] is Map) {
          final u = Map<String, dynamic>.from(data['user']);

          final loadedProv = (u['province_name'] ?? '').toString().trim();
          final loadedCity = (u['city_name'] ?? '').toString().trim();
          final loadedLat = u['latitude'] != null
              ? double.tryParse('${u['latitude']}')
              : null;
          final loadedLng = u['longitude'] != null
              ? double.tryParse('${u['longitude']}')
              : null;
          final loadedAddr = (u['address'] ?? '').toString().trim();
          final loadedName = (u['full_name'] ?? '').toString().trim();
          final loadedPhone = (u['phone'] ?? '').toString().trim();

          setState(() {
            role = (u['role_name'] ?? 'donor').toString().trim().toLowerCase();
            originalName = loadedName;
            originalPhone = loadedPhone;
            originalAddress = loadedAddr;
            originalLat = loadedLat;
            originalLng = loadedLng;

            nameCtrl.clear();
            emailCtrl.text = (u['email'] ?? email).toString();
            phoneCtrl.clear();
            ngoRegCtrl.text = (u['ngo_registration_no'] ?? '').toString();

            final vType = (u['vehicle_type'] ?? 'Motorbike').toString().trim();
            vehicleType = vehicleTypes.contains(vType) ? vType : 'Motorbike';
            vehicleNoCtrl.text = (u['vehicle_no'] ?? '').toString();

            final slot = (u['availability_slot'] ?? 'Morning')
                .toString()
                .trim();
            availabilitySlot = slots.contains(slot) ? slot : 'Morning';
            isAvailable = u['is_available'] == true;

            if (loadedProv.isNotEmpty) {
              if (!provinces.contains(loadedProv)) {
                provinces = [loadedProv, ...provinces];
              }
              province = loadedProv;
            }

            if (loadedCity.isNotEmpty) {
              final existingCities = List<String>.from(
                citiesByProvince[province] ?? [],
              );
              if (!existingCities.contains(loadedCity)) {
                citiesByProvince[province] = [loadedCity, ...existingCities];
              }
              city = loadedCity;
            }

            clearLocation();
          });
        }
      }
    } catch (e) {
      debugPrint('Profile load error: $e');
    }
  }

  String cleanText(String value) {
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

  bool matchesCityProvince({
    required String targetCity,
    required String targetProvince,
    required String displayName,
    Map? addressDetails,
  }) {
    final normCity = cleanText(targetCity);
    final normProv = cleanText(targetProvince);

    bool ok = normCity.isNotEmpty;

    if (ok) {
      final addr = addressDetails ?? {};

      final cityParts = [
        addr['city'],
        addr['town'],
        addr['village'],
        addr['municipality'],
        addr['county'],
        addr['state_district'],
        addr['suburb'],
      ].map((e) => cleanText((e ?? '').toString())).where((s) => s.isNotEmpty);

      final normDisplay = cleanText(displayName);

      ok =
          cityParts.any(
            (c) =>
                c == normCity || c.contains(normCity) || normCity.contains(c),
          ) ||
          normDisplay.contains(normCity);

      if (ok && normProv.isNotEmpty) {
        final rawState = cleanText((addr['state'] ?? '').toString());
        final isIslamabad =
            normCity == 'islamabad' || normProv.contains('islamabad');

        if (!isIslamabad && rawState.isNotEmpty) {
          ok =
              rawState == normProv ||
              rawState.contains(normProv) ||
              normProv.contains(rawState) ||
              normDisplay.contains(normProv);
        }
      }
    }

    return ok;
  }

  // FIX 1: return type now has <Map<String, dynamic>>
  Future<Map<String, dynamic>> reverseGeo(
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

        return {
          'display_name': (data['display_name'] ?? '').toString().trim(),
          'address': data['address'] is Map
              ? Map<String, dynamic>.from(data['address'])
              : <String, dynamic>{},
        };
      }
    } catch (e) {
      debugPrint('Reverse geocoding error: $e');
    }

    return {'display_name': '', 'address': <String, dynamic>{}};
  }

  Future<LatLng?> cityCenter(String targetCity, String targetProvince) async {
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
    } catch (e) {
      debugPrint('City center error: $e');
    }

    return null;
  }

  Future<void> useCurrentAddress() async {
    if (selectedCity.isEmpty || province.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select province and city first.')),
      );
      return;
    }

    setState(() => fetchingAddress = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please turn on device Location / GPS.'),
            ),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permission denied.')),
          );
        }
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Location permission permanently denied. Enable it in App Settings.',
              ),
            ),
          );
        }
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
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not get GPS fix. Try outdoors or pick from map.',
              ),
            ),
          );
        }
        return;
      }

      final currentLat = pos.latitude;
      final currentLng = pos.longitude;

      final geo = await reverseGeo(currentLat, currentLng);
      if (!mounted) return;

      final reverseDisplay = (geo['display_name'] ?? '').toString().trim();
      final reverseAddr = Map<String, dynamic>.from(geo['address'] ?? {});

      if (reverseDisplay.isNotEmpty) {
        final ok = matchesCityProvince(
          targetCity: selectedCity,
          targetProvince: province,
          displayName: reverseDisplay,
          addressDetails: reverseAddr,
        );

        if (!ok) {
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
        pickedCity = selectedCity;
        pickedProvince = province;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Location error: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => fetchingAddress = false);
      }
    }
  }

  Future<void> pickMapLocation() async {
    if (selectedCity.isEmpty || province.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select province and city first.')),
      );
      return;
    }

    if (lat != null &&
        lng != null &&
        pickedCity == selectedCity &&
        pickedProvince == province) {
      await openMapDialog(LatLng(lat!, lng!));
    } else {
      final found = await cityCenter(selectedCity, province);

      if (mounted) {
        await openMapDialog(found ?? const LatLng(33.6844, 73.0479));
      }
    }
  }

  Future<void> openMapDialog(LatLng startPoint) async {
    double tempLat = startPoint.latitude;
    double tempLng = startPoint.longitude;

    bool checking = false;
    String? errMsg;

    final mapController = MapController();
    final latInput = TextEditingController(text: tempLat.toStringAsFixed(6));
    final lngInput = TextEditingController(text: tempLng.toStringAsFixed(6));
    final searchInput = TextEditingController();

    // FIX 2: showDialog now has <Map<String, dynamic>>
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void setPoint(double nextLat, double nextLng, {double? zoom}) {
            tempLat = nextLat;
            tempLng = nextLng;
            errMsg = null;

            latInput.text = nextLat.toStringAsFixed(6);
            lngInput.text = nextLng.toStringAsFixed(6);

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
                          controller: searchInput,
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
                          final searchText = searchInput.text.trim();

                          if (searchText.isNotEmpty) {
                            try {
                              final q = Uri.encodeComponent(
                                '$searchText, $selectedCity, $province, Pakistan',
                              );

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
                                  final fLat = double.tryParse(
                                    '${list.first['lat']}',
                                  );
                                  final fLng = double.tryParse(
                                    '${list.first['lon']}',
                                  );

                                  if (fLat != null && fLng != null) {
                                    setPoint(fLat, fLng, zoom: 14);
                                  } else {
                                    setDialogState(() {
                                      errMsg = 'Invalid location coordinates.';
                                    });
                                  }
                                } else {
                                  setDialogState(() {
                                    errMsg = 'Location not found.';
                                  });
                                }
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setDialogState(() {
                                  errMsg = 'Unable to search location.';
                                });
                              }
                            }
                          }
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
                            setPoint(point.latitude, point.longitude);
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
                    controller: latInput,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Latitude'),
                  ),
                  TextField(
                    controller: lngInput,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Longitude'),
                  ),
                  if (errMsg != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        errMsg!,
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
                onPressed: checking ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: checking
                    ? null
                    : () async {
                        final pLat = double.tryParse(latInput.text.trim());
                        final pLng = double.tryParse(lngInput.text.trim());

                        if (pLat == null ||
                            pLng == null ||
                            pLat < -90 ||
                            pLat > 90 ||
                            pLng < -180 ||
                            pLng > 180) {
                          setDialogState(() {
                            errMsg = 'Enter valid latitude and longitude.';
                          });
                          return;
                        }

                        setDialogState(() {
                          checking = true;
                          errMsg = null;
                        });

                        final geo = await reverseGeo(pLat, pLng);
                        if (!ctx.mounted) return;

                        final display = (geo['display_name'] ?? '')
                            .toString()
                            .trim();
                        final addrDetails = Map<String, dynamic>.from(
                          geo['address'] ?? {},
                        );

                        final ok = matchesCityProvince(
                          targetCity: selectedCity,
                          targetProvince: province,
                          displayName: display,
                          addressDetails: addrDetails,
                        );

                        if (!ok) {
                          setDialogState(() {
                            checking = false;
                            errMsg =
                                "Selected city and selected map address don't match";
                          });
                        } else {
                          Navigator.of(ctx).pop({
                            'lat': pLat,
                            'lng': pLng,
                            'address': display.isNotEmpty
                                ? display
                                : '$selectedCity, $province',
                          });
                        }
                      },
                child: checking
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

    latInput.dispose();
    lngInput.dispose();
    searchInput.dispose();

    if (result != null && mounted) {
      setState(() {
        lat = result['lat'] as double;
        lng = result['lng'] as double;
        pickedAddress = result['address'] as String;
        pickedCity = selectedCity;
        pickedProvince = province;
      });
    }
  }

  Future<void> saveProfile() async {
    final fullName = nameCtrl.text.trim();
    final email = emailCtrl.text.trim().toLowerCase();
    final phone = phoneCtrl.text.trim();
    final password = passwordCtrl.text;
    final address = (pickedAddress ?? '').trim();

    bool valid = true;
    String errorText = '';

    if (email.isEmpty) {
      valid = false;
      errorText = 'Please enter your email address.';
    } else if (!_gmailRegex.hasMatch(email)) {
      valid = false;
      errorText =
          'Enter a valid Gmail address (letters, numbers, _ or . before @gmail.com).';
    } else if (password.isEmpty) {
      valid = false;
      errorText = 'Please enter your password to confirm update.';
    } else if (phone.isNotEmpty && !_phoneRegex.hasMatch(phone)) {
      valid = false;
      errorText = 'Phone number must be 11 digits and start with 03.';
    } else if (needsLocation &&
        (address.isNotEmpty || lat != null || lng != null) &&
        (pickedCity != selectedCity || pickedProvince != province)) {
      valid = false;
      errorText = "Selected city and selected map address don't match";
    }

    if (!valid) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorText)));
      return;
    }

    setState(() => isSaving = true);

    try {
      final resolvedName = fullName.isNotEmpty ? fullName : originalName;
      final resolvedPhone = phone.isNotEmpty ? phone : originalPhone;
      final hasNewLocation = address.isNotEmpty || (lat != null && lng != null);
      final resolvedAddress = address.isNotEmpty ? address : originalAddress;
      final resolvedLat = lat ?? originalLat;
      final resolvedLng = lng ?? originalLng;

      final res = await http.post(
        Uri.parse('$baseUrl/api/profile/update'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'current_email': currentEmail.isNotEmpty ? currentEmail : email,
          'password': password,
          'full_name': fullName.isNotEmpty ? fullName : null,
          'email': email,
          'phone_number': phone.isNotEmpty ? phone : null,
          'province_name': isManager
              ? null
              : (province.isNotEmpty ? province : null),
          'city_name': isManager
              ? null
              : (selectedCity.isNotEmpty ? selectedCity : null),
          'address': hasNewLocation && resolvedAddress.isNotEmpty
              ? resolvedAddress
              : null,
          'latitude': hasNewLocation ? resolvedLat : null,
          'longitude': hasNewLocation ? resolvedLng : null,
          'resolved_full_name': resolvedName.isNotEmpty ? resolvedName : null,
          'resolved_phone_number': resolvedPhone.isNotEmpty
              ? resolvedPhone
              : null,
          'registration_no': ngoRegCtrl.text.trim().isNotEmpty
              ? ngoRegCtrl.text.trim()
              : null,
          'vehicle_type': vehicleType,
          'vehicle_no': vehicleNoCtrl.text.trim().isNotEmpty
              ? vehicleNoCtrl.text.trim()
              : null,
          'availability_slot': availabilitySlot,
          'is_available': isAvailable,
        }),
      );

      if (!mounted) return;

      final data = jsonDecode(res.body);

      if (res.statusCode == 200 && data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();

        await prefs.setString('email', email);
        await prefs.setString('user_email', email);
        await prefs.setString('loggedInEmail', email);

        UserSession.loggedInEmail = email;

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppPalette.teal,
              content: Text(data['message'] ?? 'Profile updated!'),
            ),
          );

          Navigator.of(context).pop(true);
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text(data['message'] ?? 'Update failed!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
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
    ValueChanged<String?>? onChanged,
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
      appBar: AppBar(title: const Text('Update Profile')),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppPalette.teal),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Full Name (Optional)'),
                  const SizedBox(height: 6),
                  _field(
                    originalName.isNotEmpty
                        ? 'Current: $originalName (leave empty to keep)'
                        : 'Full Name (Optional)',
                    nameCtrl,
                  ),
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
                              Text(
                                isManager
                                    ? 'Province (Locked)'
                                    : 'Province (Optional)',
                              ),
                              const SizedBox(height: 6),
                              _dropdown(
                                provinces,
                                province,
                                isManager
                                    ? null
                                    : (v) {
                                        if (v == null) return;

                                        setState(() {
                                          province = v;
                                          final list =
                                              citiesByProvince[province] ?? [];
                                          city = list.isNotEmpty
                                              ? list.first
                                              : '';
                                          clearLocation();
                                        });
                                      },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isManager ? 'City (Locked)' : 'City (Optional)',
                              ),
                              const SizedBox(height: 6),
                              _dropdown(
                                cityList,
                                selectedCity,
                                isManager
                                    ? null
                                    : (v) {
                                        if (v == null) return;

                                        setState(() {
                                          city = v;
                                          clearLocation();
                                        });
                                      },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  if (needsLocation) ...[
                    Text(
                      role == 'ngo'
                          ? 'NGO Location (Optional)'
                          : 'Donor Location (Optional)',
                    ),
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
                            onPressed: fetchingAddress
                                ? null
                                : useCurrentAddress,
                            icon: fetchingAddress
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.my_location),
                            label: const Text('Current Address'),
                          ),
                        ),
                      ],
                    ),
                    if (pickedAddress != null ||
                        (lat != null && lng != null)) ...[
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                ),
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
                    ] else if (originalAddress.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Saved address kept if unchanged: $originalAddress',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                  if (role == 'ngo') ...[
                    const Text('NGO Registration No. (Optional)'),
                    const SizedBox(height: 6),
                    _field('Registration Number', ngoRegCtrl),
                  ],
                  if (role == 'rider') ...[
                    const Text('Vehicle Type (Optional)'),
                    const SizedBox(height: 6),
                    _dropdown(vehicleTypes, vehicleType, (v) {
                      setState(() {
                        vehicleType = v ?? 'Motorbike';
                      });
                    }),
                    const SizedBox(height: 12),
                    const Text('Vehicle Number (Optional)'),
                    const SizedBox(height: 6),
                    _field('e.g. ABC-123', vehicleNoCtrl),
                    const Text('Availability Slot (Optional)'),
                    const SizedBox(height: 6),
                    _dropdown(slots, availabilitySlot, (v) {
                      setState(() {
                        availabilitySlot = v ?? 'Morning';
                      });
                    }),
                    const SizedBox(height: 12),
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppPalette.fieldBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Available for Deliveries'),
                        value: isAvailable,
                        activeThumbColor: AppPalette.teal,
                        onChanged: (val) {
                          setState(() {
                            isAvailable = val;
                          });
                        },
                      ),
                    ),
                  ],
                  const Text('Email *'),
                  const SizedBox(height: 6),
                  _field(
                    'example_1.name@gmail.com',
                    emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[a-zA-Z0-9._@]'),
                      ),
                    ],
                  ),
                  const Text('Phone (Optional)'),
                  const SizedBox(height: 6),
                  _field(
                    originalPhone.isNotEmpty
                        ? 'Current: $originalPhone (leave empty to keep)'
                        : '03XXXXXXXXX (Optional)',
                    phoneCtrl,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(11),
                    ],
                  ),
                  const Text('Password *'),
                  const SizedBox(height: 6),
                  _field(
                    'Enter current password to save',
                    passwordCtrl,
                    obscure: hidePassword,
                    suffixIcon: IconButton(
                      icon: Icon(
                        hidePassword ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () {
                        setState(() {
                          hidePassword = !hidePassword;
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: isSaving ? null : saveProfile,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.loginTeal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: isSaving
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text('Save Changes'),
                  ),
                ],
              ),
            ),
    );
  }
}
