import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'views/practice/practice_screen.dart';

/// Student trial. No Firebase sign-in, campus data or backend is required.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MaterialApp(
      title: 'CareerTwin Student Trial',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.warmTheme,
      home: const PracticeScreen()));
}
