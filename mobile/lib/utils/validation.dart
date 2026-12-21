import 'dart:convert';
import 'dart:math' as math;

import 'format.dart';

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

/// The problem with an email address, or null when it looks fine.
String? emailProblem(String email) {
  final trimmed = email.trim();
  if (trimmed.isEmpty) return 'Enter your email address.';
  if (trimmed.length > emailMax || !_email.hasMatch(trimmed)) return 'Enter a valid email address.';
  return null;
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

// ------------------------------------------------------------------------------ the game's own forms

const int frontNameMin = 2;
const int frontNameMax = 40;
const int chargeMax = 200;
const int consultTextMax = 2000;

final RegExp _forbiddenInName = RegExp(r'[\u0000-\u001f\u007f<>]');
final RegExp _amount = RegExp(r'^\d+(\.\d{1,2})?$');

/// Trims and collapses runs of white space, as the server does with a front's name.
String normalizeName(String name) => name.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty).join(' ');

/// Keeps an effort inside the range the server allows, to two decimals.
double clampEffort(double value, {required double min, required double max}) {
  if (!value.isFinite) return min;
  return (math.min(math.max(value, min), max) * 100).round() / 100;
}

enum FrontField { name, type }

Map<FrontField, String> validateFront({required String name, required String type, required List<String> validTypes}) {
  final errors = <FrontField, String>{};
  final clean = normalizeName(name);
  final length = runeCount(clean);
  if (clean.isEmpty) {
    errors[FrontField.name] = 'Give the front a name.';
  } else if (length < frontNameMin || length > frontNameMax) {
    errors[FrontField.name] = 'The name must be $frontNameMin-$frontNameMax characters.';
  } else if (_forbiddenInName.hasMatch(clean)) {
    errors[FrontField.name] = 'The name cannot contain < or > or control characters.';
  }
  if (type.isEmpty) {
    errors[FrontField.type] = 'Pick a type of business.';
  } else if (!validTypes.contains(type)) {
    errors[FrontField.type] = 'Pick one of the listed types.';
  }
  return errors;
}

/// Reads "$1,234.50" or "1234" as a number of dollars; anything else (including 3 decimals) is null.
double? parseAmount(String text) {
  var cleaned = text.trim();
  if (cleaned.startsWith('\$')) cleaned = cleaned.substring(1);
  cleaned = cleaned.replaceAll(',', '').trim();
  if (!_amount.hasMatch(cleaned)) return null;
  final value = double.tryParse(cleaned);
  return value != null && value.isFinite ? value : null;
}

enum LaunderField { amount, front }

Map<LaunderField, String> validateLaunder({
  required String amount,
  required int? frontId,
  required double min,
  required double dirty,
  required List<int> openFrontIds,
}) {
  final errors = <LaunderField, String>{};
  final value = parseAmount(amount);
  if (value == null) {
    errors[LaunderField.amount] = 'Enter an amount in dollars, for example 5000.';
  } else if (value < min) {
    errors[LaunderField.amount] = 'The minimum transfer is ${formatMoney(min)}.';
  } else if (value > dirty) {
    errors[LaunderField.amount] = 'You only have ${formatMoney(dirty)} in dirty money.';
  }

  if (frontId == null) {
    errors[LaunderField.front] = 'Choose which front business to use.';
  } else if (!openFrontIds.contains(frontId)) {
    errors[LaunderField.front] = 'Choose one of your open front businesses.';
  }
  return errors;
}

enum ConsultField { charge, evidence, context }

Map<ConsultField, String> validateConsult({required String charge, required String evidence, required String context}) {
  final errors = <ConsultField, String>{};
  final trimmedCharge = charge.trim();
  if (trimmedCharge.isEmpty) {
    errors[ConsultField.charge] = 'Describe the charge.';
  } else if (runeCount(trimmedCharge) > chargeMax) {
    errors[ConsultField.charge] = 'The charge must be at most $chargeMax characters.';
  }
  if (runeCount(evidence.trim()) > consultTextMax) {
    errors[ConsultField.evidence] = 'The evidence must be at most $consultTextMax characters.';
  }
  if (runeCount(context.trim()) > consultTextMax) {
    errors[ConsultField.context] = 'Your situation must be at most $consultTextMax characters.';
  }
  return errors;
}
