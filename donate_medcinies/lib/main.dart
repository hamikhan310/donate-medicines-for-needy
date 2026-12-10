// lib/main.dart

import 'package:flutter/material.dart';
import 'session.dart';
import 'theme_colors.dart';
import 'screens/auth/login_screen.dart';
import 'screens/donor/donor_home_screen.dart';
import 'screens/ngo/ngo_dashboard.dart';
import 'screens/rider/rider_dashboard.dart';
import 'screens/manager/manager_dashboard.dart';
import 'screens/supervisor/supervisor_home_screen.dart';
import 'screens/staff/sorter_dashboard.dart';
import 'screens/staff/dispatcher_dashboard.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await UserSession.loadSession();
  runApp(const DonateMedicinesApp());
}

class DonateMedicinesApp extends StatelessWidget {
  const DonateMedicinesApp({super.key});

  Widget _getInitialScreen() {
    final email = UserSession.loggedInEmail ?? '';
    final role = (UserSession.role ?? '').toLowerCase().trim();

    if (email.isEmpty || role.isEmpty) {
      return const LoginScreen();
    }

    switch (role) {
      case 'donor':
        return const DonorHomeScreen();
      case 'ngo':
        return const NgoDashboard();
      case 'rider':
        return const RiderDashboard();
      case 'manager':
      case 'warehouse manager':
        return const ManagerDashboard();
      case 'supervisor':
      case 'admin':
        return const SupervisorHomeScreen();
      case 'sorter':
        return const SorterDashboard();
      case 'dispatcher':
        return const DispatcherDashboard();
      default:
        return const LoginScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Donate Medicines',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppPalette.white,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppPalette.teal,
          primary: AppPalette.teal,
        ),
      ),
      home: _getInitialScreen(),
    );
  }
}
