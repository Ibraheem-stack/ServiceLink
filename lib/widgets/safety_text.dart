
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SafetyText extends StatelessWidget {
  const SafetyText({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.verified_user,
          color: AppTheme.teal,
          size: 22,
        ),
        SizedBox(width: 10),
        Text(
          'Your details are safe with ServiceLink',
          style: TextStyle(
            color: AppTheme.muted,
            fontSize: 14,
          ),
        ),
      ],
    );
  }
}
