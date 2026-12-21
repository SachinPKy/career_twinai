import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/student_provider.dart';
import 'providers/skill_provider.dart';
import 'views/auth/login_screen.dart';
import 'services/credential_service.dart';

/// Entry point of the Digital Twin Academic Advisor application.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final campus = Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  CredentialService.clearLegacyPasswords();
  runApp(DigitalTwinAdvisorApp(
      campus: campus.then((_) => true).catchError((_) => false)));
}

class DigitalTwinAdvisorApp extends StatelessWidget {
  final Future<bool>? campus;
  const DigitalTwinAdvisorApp({super.key, this.campus});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthStateProvider()),
        ChangeNotifierProvider(create: (_) => StudentProvider()),
        ChangeNotifierProvider(create: (_) => SkillProvider()),
      ],
      child: MaterialApp(
        title: 'CareerTwin',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.warmTheme,
        home: LoginScreen(campus: campus),
      ),
    );
  }
}
