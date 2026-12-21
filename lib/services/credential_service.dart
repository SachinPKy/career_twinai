import 'package:shared_preferences/shared_preferences.dart';

class CredentialService {
  static Future<void> clearLegacyPasswords() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((key) =>
        key.startsWith('perm_pass_') || key.startsWith('has_reset_'))) {
      await prefs.remove(key);
    }
  }
}
