// lib/screens/auth/login_screen.dart

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../theme_colors.dart';
import '../../session.dart';
import '../supervisor/supervisor_home_screen.dart';
import '../manager/manager_dashboard.dart';
import '../donor/donor_home_screen.dart';
import '../staff/sorter_dashboard.dart';
import '../staff/dispatcher_dashboard.dart';
import '../rider/rider_dashboard.dart';
import '../ngo/ngo_dashboard.dart';
import 'signup_screen.dart';
import 'forgot_password.dart';
import '../../config.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {

  final String baseUrl = ApiConfig.baseUrl;
  String role = 'donor';
  bool obscurePassword = true;
  bool isLoading = false;

  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  final roles = [
    'donor',
    'ngo',
    'rider',
    'manager',
    'supervisor',
    'sorter',
    'dispatcher',
  ];

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void _showStatusDialog(String title, String message, Color color) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.info_outline, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: TextStyle(color: color, fontSize: 18)),
            ),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 15)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> login() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    // Input Validations (Handled strictly in Dart)
    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter email and password!')),
      );
      return;
    }

    if (!email.contains('@') || !email.contains('.')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid email address!')),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final url = Uri.parse('$baseUrl/api/login');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password, 'role': role}),
      );

      if (!mounted) return;

      if (!response.body.trim().startsWith('{')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Server (${response.statusCode}): ${response.body}'),
            duration: const Duration(seconds: 6),
          ),
        );
        return;
      }

      final data = jsonDecode(response.body);

      // 1. Role mismatch or Pending / Rejected Check (403)
      if (response.statusCode == 403) {
        final approvalStatus = (data['approval_status'] ?? '').toString();
        if (approvalStatus == 'pending') {
          final isStaff = role == 'sorter' || role == 'dispatcher';
          _showStatusDialog(
            'Request Still Pending',
            isStaff
                ? 'Request is still pending. Please wait for Warehouse Manager approval.'
                : 'Request is still pending. Please wait for Supervisor approval.',
            Colors.orange,
          );
        } else if (approvalStatus == 'rejected') {
          _showStatusDialog(
            'Request Declined',
            'Sorry, your request was declined.',
            Colors.red,
          );
        } else if (approvalStatus == 'inactive') {
          _showStatusDialog(
            'Account Inactive',
            'Your account is currently inactive.',
            Colors.red,
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Access denied!'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // 2. Successful Login -> Save UserSession & Navigate
      if (response.statusCode == 200 && data['success'] == true) {
        final user = data['user'];
        final String userEmail = (user['email'] ?? email).toString();
        final String userRole = (user['role'] ?? role).toString().toLowerCase();

        await UserSession.saveSession(userEmail, userRole);
        if (!mounted) return;

        if (userRole == 'supervisor' || userRole == 'admin') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const SupervisorHomeScreen()),
          );
        } else if (userRole == 'manager' || userRole == 'warehouse manager') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const ManagerDashboard()),
          );
        } else if (userRole == 'sorter') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const SorterDashboard()),
          );
        } else if (userRole == 'dispatcher') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const DispatcherDashboard()),
          );
        } else if (userRole == 'donor') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const DonorHomeScreen()),
          );
        } else if (userRole == 'rider') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const RiderDashboard()),
          );
        } else if (userRole == 'ngo') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const NgoDashboard()),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Welcome ${user['full_name']} ($userRole)!'),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? data['error'] ?? 'Login failed!'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Connection error: $e')));
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Widget buildDropdown({
    required List<String> items,
    required String value,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppPalette.fieldBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down,
            color: AppPalette.textGrey,
          ),
          style: const TextStyle(fontSize: 15, color: Color(0xFF1F2226)),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget buildTextField({
    required String hint,
    required TextEditingController controller,
    bool obscure = false,
    Widget? suffix,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppPalette.fieldBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextFormField(
        controller: controller,
        obscureText: obscure,
        style: const TextStyle(fontSize: 15, color: Color(0xFF1F2226)),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AppPalette.textGrey),
          border: InputBorder.none,
          suffixIcon: suffix,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 40),
              const Text(
                'Welcome Back',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2226),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Sign in to continue',
                style: TextStyle(fontSize: 14, color: AppPalette.textGrey),
              ),
              const SizedBox(height: 28),

              // Role Dropdown
              const Text(
                'Role',
                style: TextStyle(fontSize: 13, color: AppPalette.textGrey),
              ),
              const SizedBox(height: 8),
              buildDropdown(
                items: roles,
                value: role,
                onChanged: (v) => setState(() => role = v!),
              ),
              const SizedBox(height: 16),

              // Email
              const Text(
                'Email',
                style: TextStyle(fontSize: 13, color: AppPalette.textGrey),
              ),
              const SizedBox(height: 8),
              buildTextField(
                hint: 'ali@example.com',
                controller: emailController,
              ),
              const SizedBox(height: 16),

              // Password
              const Text(
                'Password',
                style: TextStyle(fontSize: 13, color: AppPalette.textGrey),
              ),
              const SizedBox(height: 8),
              buildTextField(
                hint: '••••••••',
                controller: passwordController,
                obscure: obscurePassword,
                suffix: IconButton(
                  icon: Icon(
                    obscurePassword ? Icons.visibility_off : Icons.visibility,
                    color: AppPalette.textGrey,
                  ),
                  onPressed: () =>
                      setState(() => obscurePassword = !obscurePassword),
                ),
              ),
              const SizedBox(height: 10),

              // Forgot Password Link
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ForgotPasswordScreen(),
                      ),
                    );
                  },
                  child: const Text(
                    'Forgot Password?',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.teal,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // Login Button
              InkWell(
                onTap: isLoading ? null : login,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: AppPalette.loginTeal,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Login',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // Sign Up Link
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    "Don't have an account? ",
                    style: TextStyle(fontSize: 14, color: AppPalette.textGrey),
                  ),
                  InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SignupScreen()),
                      );
                    },
                    child: const Text(
                      'Sign Up',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.teal,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
