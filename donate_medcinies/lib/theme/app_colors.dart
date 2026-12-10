// app_colors.dart
// Single source of truth for every color in the app.
// Never create a local color class inside a screen file.

import 'package:flutter/material.dart';

class AppColors {
  // ---------------- Brand ----------------
  static const Color teal = Color(0xFF0E8A72);
  static const Color ink = Color(0xFF101828);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF111111);
  static const Color grey = Color(0xFF7A7A7A);
  static const Color line = Color(0xFFEDEDED);

  // ---------------- Pastel surfaces ----------------
  static const Color mint = Color(0xFFE4F7F0);
  static const Color yellow = Color(0xFFFDF3D6);
  static const Color blue = Color(0xFFE7F0FE);
  static const Color green = Color(0xFFDFF6E4);
  static const Color pink = Color(0xFFFDE3E3);

  // ---------------- Text on pastels ----------------
  static const Color orangeText = Color(0xFFE2A23C);
  static const Color blueText = Color(0xFF3B6FD4);
  static const Color greenText = Color(0xFF1FA855);
  static const Color redText = Color(0xFFE04B4B);

  // ---------------- Success / notice screens ----------------
  static const Color circle = Color(0xFFDFF5E6);
  static const Color tick = Color(0xFF6FAE3F);
  static const Color notice = Color(0xFFFDF2C9);
  static const Color noticeText = Color(0xFFC87A11);
  static const Color noticeBody = Color(0xFF5B4A2E);
  static const Color greyButton = Color(0xFFF2F4F7);
}
