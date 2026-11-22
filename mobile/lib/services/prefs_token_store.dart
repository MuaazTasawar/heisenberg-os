import 'package:shared_preferences/shared_preferences.dart';

import 'token_store.dart';

/// Keeps the token in the phone's preferences, so the player stays signed in.
class PrefsTokenStore implements TokenStore {
  const PrefsTokenStore();

  // The key the first version of the app used, so players who are signed in stay signed in.
  static const String _key = 'token';

  @override
  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  @override
  Future<void> write(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, token);
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
