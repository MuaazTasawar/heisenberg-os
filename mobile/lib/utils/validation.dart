import 'dart:convert';

// The same rules as the backend and the web app. The server stays the authority: these checks
// only save a round trip and point at the field that needs attention.

const int usernameMin = 3;
const int usernameMax = 32;
const int passwordMin = 8;
const int passwordMaxBytes = 72; // bcrypt ignores everything after 72 bytes
const int aliasMax = 64;
const int emailMax = 254;

final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final RegExp _username = RegExp(r'^[a-z0-9_.-]+$');

enum LoginField { email, password }

enum RegisterField { username, email, alias, password, confirm }

/// Characters as people count them (an emoji is one, although it takes several bytes).
int runeCount(String text) => text.runes.length;

int byteLength(String text) => utf8.encode(text).length;

Map<LoginField, String> validateLogin({required String email, required String password}) {
  final errors = <LoginField, String>{};
  final trimmed = email.trim();
  if (trimmed.isEmpty) {
    errors[LoginField.email] = 'Enter your email address.';
  } else if (!_email.hasMatch(trimmed)) {
    errors[LoginField.email] = 'Enter a valid email address.';
  }
  if (password.isEmpty) errors[LoginField.password] = 'Enter your password.';
  return errors;
}

Map<RegisterField, String> validateRegistration({
  required String username,
  required String email,
  required String alias,
  required String password,
  required String confirm,
}) {
  final errors = <RegisterField, String>{};

  final name = username.trim().toLowerCase();
  final length = runeCount(name);
  if (name.isEmpty) {
    errors[RegisterField.username] = 'Choose a username.';
  } else if (length < usernameMin || length > usernameMax || !_username.hasMatch(name)) {
    errors[RegisterField.username] =
        'Username must be $usernameMin-$usernameMax characters: letters, numbers, dot, dash or underscore.';
  }

  final mail = email.trim().toLowerCase();
  if (mail.isEmpty) {
    errors[RegisterField.email] = 'Enter your email address.';
  } else if (mail.length > emailMax || !_email.hasMatch(mail)) {
    errors[RegisterField.email] = 'Enter a valid email address.';
  }

  if (runeCount(alias.trim()) > aliasMax) {
    errors[RegisterField.alias] = 'Alias must be at most $aliasMax characters.';
  }

  if (runeCount(password) < passwordMin) {
    errors[RegisterField.password] = 'Password must be at least $passwordMin characters.';
  } else if (byteLength(password) > passwordMaxBytes) {
    errors[RegisterField.password] =
        'Password must be at most $passwordMaxBytes bytes (long passwords or unusual characters count for more than one byte each).';
  }

  if (confirm != password) errors[RegisterField.confirm] = 'The passwords do not match.';
  return errors;
}

/// What is sent to the server: trimmed, lower-cased where the server does the same, no empty alias.
Map<String, String> toRegisterBody({
  required String username,
  required String email,
  required String alias,
  required String password,
}) {
  final trimmedAlias = alias.trim();
  return <String, String>{
    'username': username.trim().toLowerCase(),
    'email': email.trim().toLowerCase(),
    'password': password,
    if (trimmedAlias.isNotEmpty) 'alias': trimmedAlias,
  };
}
