
import 'package:flutter/material.dart';

class AppTheme {
  static const navy = Color(0xFF193752);
  static const blue = Color(0xFF2861F0);
  static const background = Color(0xFFF3F6FC);
  static const muted = Color(0xFF647894);
  static const darkText = Color(0xFF192338);
  static const teal = Color(0xFF00BFAE);

  static ThemeData get lightTheme {
    return ThemeData(
      scaffoldBackgroundColor: background,
      fontFamily: 'Roboto',
      colorScheme: ColorScheme.fromSeed(seedColor: blue),
      useMaterial3: true,
    );
  }

  static ButtonStyle buttonStyle() {
    return ElevatedButton.styleFrom(
      backgroundColor: blue,
      foregroundColor: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      textStyle: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static InputDecoration inputDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: muted, fontSize: 16),
      suffixIcon: Icon(icon, color: muted),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 18,
        vertical: 20,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDCE5F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: blue, width: 1.5),
      ),
    );
  }
}
