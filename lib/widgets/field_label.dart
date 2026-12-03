
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class FieldLabel extends StatelessWidget {
  final String text;

  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppTheme.darkText,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
