import 'package:flutter/foundation.dart';

import '../services/api_service.dart';
import '../utils/validation.dart';

enum AuthStatus {
  /// The app has not yet found out whether the saved token still works.
  unknown,
  authenticated,
  anonymous,
}

/// The signed-in player, as the API describes them.
class SessionUser {
  const SessionUser({
    required this.username,
    required this.email,
    required this.alias,
    this.leaderboardHidden = false,
    this.emailUnverified = false,
    this.twoFactorEnabled = false,
  });

  factory SessionUser.fromJson(Map<String, dynamic> json) {
    String text(String key) {
      final value = json[key];
      return value is String ? value : '';
    }

    return SessionUser(
      username: text('username'),
      email: text('email'),
      alias: text('alias'),
      leaderboardHidden: json['leaderboard_hidden'] == true,
      emailUnverified: json['email_unverified'] == true,
      twoFactorEnabled: json['two_factor_enabled_at'] is String,
    );
  }

  final String username;
  final String email;
  final String alias;

  /// Kept off the public leaderboard.
  final bool leaderboardHidden;

  /// The server can send email and is waiting for this address to be verified.
  final bool emailUnverified;

  /// Signing in takes a code from an authenticator app too.
  final bool twoFactorEnabled;

  /// The name to greet the player with.
  String get displayName => alias.isNotEmpty ? alias : username;
}

/// Who is signed in. Screens do not navigate after signing in or out: the app shows the screen
/// that fits [status].
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._api) {
    _api.onUnauthorized = _sessionLost;
  }

  final ApiService _api;

  AuthStatus _status = AuthStatus.unknown;
  SessionUser? _user;
  String? _notice;

  AuthStatus get status => _status;
  SessionUser? get user => _user;
  bool get isAuthenticated => _status == AuthStatus.authenticated;

  /// Why the player is back at the sign-in screen, when it was not their doing.
  String? get notice => _notice;

  /// Finds out whether the saved token still works. Throws [ApiException] when the server cannot
  /// be reached, so the caller can offer a retry; the status stays [AuthStatus.unknown] then.
  Future<void> restore() async {
    final token = await _api.readToken();
    if (token == null || token.isEmpty) {
      _become(AuthStatus.anonymous, null);
      return;
    }
    try {
      final data = await _api.get('/auth/me');
      _become(AuthStatus.authenticated, SessionUser.fromJson(dataMap(data)));
    } on ApiException catch (error) {
      if (error.kind != ApiErrorKind.unauthorized) rethrow;
      await _api.clearToken();
      _become(AuthStatus.anonymous, null);
    }
  }

  /// Signs in. For players with two-factor sign-in it returns a challenge for [finishLogin] and
  /// nobody is signed in yet; otherwise it returns null. Throws [ApiException] with a message for
  /// the player when signing in fails.
  Future<String?> login({required String email, required String password}) async {
    final data = dataMap(await _api.post('/auth/login', <String, String>{
      'email': email.trim(),
      'password': password,
    }));
    final challenge = data['challenge'];
    if (challenge is String && challenge.isNotEmpty) return challenge;
    await _startSession(data);
    return null;
  }

  /// The second step of signing in. [ApiErrorKind.unauthorized] means the first step must be repeated.
  Future<void> finishLogin({required String challenge, required String code}) async {
    await _startSession(dataMap(await _api.post('/auth/login/2fa', <String, String>{'challenge': challenge, 'code': code})));
  }

  Future<void> _startSession(Map<String, dynamic> data) async {
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException(ApiErrorKind.malformed, 'The server sent an answer the app did not understand.');
    }
    final user = SessionUser.fromJson(dataMap(data['user']));
    await _api.setToken(token);
    _become(AuthStatus.authenticated, user);
  }

  /// Creates the account, then signs in with it (as the web app does).
  Future<void> register({
    required String username,
    required String email,
    required String password,
    String alias = '',
  }) async {
    final body = toRegisterBody(username: username, email: email, alias: alias, password: password);
    await _api.post('/auth/register', body);
    try {
      await login(email: body['email']!, password: password);
    } on ApiException catch (error) {
      throw ApiException(
        error.kind,
        'Your account was created, but signing in failed: ${error.message} Try signing in from the sign-in screen.',
        statusCode: error.statusCode,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
  }

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout');
    } on ApiException catch (_) {
      // Signing out must work offline too: the token is forgotten below either way.
    }
    await _api.clearToken();
    _become(AuthStatus.anonymous, null);
  }

  /// Asks for a password reset link by email. The server answers the same whether or not the
  /// address has an account. Throws [ApiException] when it cannot (no mail server, say).
  Future<void> requestPasswordReset(String email) async {
    await _api.post('/auth/password-reset', <String, String>{'email': email.trim().toLowerCase()});
  }

  /// Asks for another verification email.
  Future<void> resendVerification() async {
    await _api.post('/auth/verify-email/resend');
  }

  /// Starts the two-factor setup and returns the key for the player's authenticator app.
  Future<String> setupTwoFactor(String password) async {
    final data = dataMap(await _api.post('/auth/2fa/setup', <String, String>{'password': password}));
    final secret = data['secret'];
    if (secret is! String || secret.isEmpty) {
      throw const ApiException(ApiErrorKind.malformed, 'The server sent an answer the app did not understand.');
    }
    return secret;
  }

  /// Turns two-factor sign-in on and returns the recovery codes, which cannot be asked for again.
  Future<List<String>> enableTwoFactor(String code) async {
    final data = dataMap(await _api.post('/auth/2fa/enable', <String, String>{'code': code}));
    final codes = data['recovery_codes'];
    final user = _user;
    if (user != null) {
      _become(
        AuthStatus.authenticated,
        SessionUser(
          username: user.username,
          email: user.email,
          alias: user.alias,
          leaderboardHidden: user.leaderboardHidden,
          emailUnverified: user.emailUnverified,
          twoFactorEnabled: true,
        ),
      );
    }
    return codes is List ? codes.whereType<String>().toList() : const <String>[];
  }

  Future<void> disableTwoFactor({required String password, required String code}) async {
    final data = await _api.post('/auth/2fa/disable', <String, String>{'password': password, 'code': code});
    _become(AuthStatus.authenticated, SessionUser.fromJson(dataMap(data)));
  }

  /// Shows or hides the player on the public leaderboard.
  Future<void> setLeaderboardHidden(bool hidden) async {
    final data = await _api.patch('/auth/me', <String, Object>{'leaderboard_hidden': hidden});
    _become(AuthStatus.authenticated, SessionUser.fromJson(dataMap(data)));
  }

  /// Deletes the account and everything in it. Throws [ApiException] (403 for a wrong password)
  /// and keeps the session when the server refuses.
  Future<void> deleteAccount(String password) async {
    await _api.delete('/auth/account', <String, String>{'password': password});
    await _api.clearToken();
    _notice = 'Your account and everything in it was deleted.';
    _status = AuthStatus.anonymous;
    _user = null;
    notifyListeners();
  }

  /// Forgets the saved session without asking the server (for when it cannot be reached).
  Future<void> discardSession() async {
    await _api.clearToken();
    _become(AuthStatus.anonymous, null);
  }

  void _sessionLost() {
    // A late 401 for a request that was already on its way when the player signed out is not
    // a lost session.
    if (_status != AuthStatus.authenticated) return;
    _notice = 'Your session ended. Please sign in again.';
    _status = AuthStatus.anonymous;
    _user = null;
    notifyListeners();
  }

  void _become(AuthStatus status, SessionUser? user) {
    _status = status;
    _user = user;
    if (status == AuthStatus.authenticated) _notice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _api.onUnauthorized = null;
    super.dispose();
  }
}
