import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/utils/validation.dart';

Map<RegisterField, String> register({
  String username = 'walter',
  String email = 'walt@example.com',
  String alias = '',
  String password = 'blue-sky-1',
  String? confirm,
}) {
  return validateRegistration(username: username, email: email, alias: alias, password: password, confirm: confirm ?? password);
}

void main() {
  group('character and byte counts', () {
    test('count characters as people do', () {
      expect(runeCount('abc'), 3);
      expect(runeCount('\u{1F600}\u{1F600}'), 2);
      expect(byteLength('abc'), 3);
      expect(byteLength('\u00e9'), 2);
      expect(byteLength('\u{1F600}'), 4);
    });
  });

  group('validateLogin', () {
    test('accepts an email and a password', () {
      expect(validateLogin(email: ' walt@example.com ', password: 'x'), isEmpty);
    });

    test('asks for both', () {
      final errors = validateLogin(email: '  ', password: '');
      expect(errors[LoginField.email], 'Enter your email address.');
      expect(errors[LoginField.password], 'Enter your password.');
    });

    test('rejects an email that is not an email', () {
      for (final email in <String>['walt', 'walt@', '@example.com', 'walt@example', 'a b@example.com']) {
        expect(validateLogin(email: email, password: 'x')[LoginField.email], 'Enter a valid email address.', reason: email);
      }
    });

    test('does not trim the password', () {
      expect(validateLogin(email: 'a@b.co', password: ' '), isEmpty);
    });
  });

  group('validateRegistration', () {
    test('accepts a good registration, with or without an alias', () {
      expect(register(), isEmpty);
      expect(register(alias: 'Heisenberg'), isEmpty);
    });

    test('checks the username after it is trimmed and lower-cased', () {
      expect(register(username: '  Walter.White_1 '), isEmpty);
      expect(register(username: ''), <RegisterField, String>{RegisterField.username: 'Choose a username.'});
      const message = 'Username must be 3-32 characters: letters, numbers, dot, dash or underscore.';
      expect(register(username: 'ab')[RegisterField.username], message);
      expect(register(username: 'a' * 33)[RegisterField.username], message);
      expect(register(username: 'a' * 32), isEmpty);
      expect(register(username: 'has space')[RegisterField.username], message);
      expect(register(username: 'h\u00e9llo')[RegisterField.username], message);
    });

    test('checks the email', () {
      expect(register(email: '')[RegisterField.email], 'Enter your email address.');
      expect(register(email: 'nope')[RegisterField.email], 'Enter a valid email address.');
      expect(register(email: '${'a' * 250}@b.co')[RegisterField.email], 'Enter a valid email address.');
    });

    test('limits the alias to 64 characters', () {
      expect(register(alias: 'a' * 64), isEmpty);
      expect(register(alias: 'a' * 65)[RegisterField.alias], 'Alias must be at most 64 characters.');
      expect(register(alias: '\u{1F600}' * 64), isEmpty);
    });

    test('wants at least 8 characters, counted as people count them', () {
      expect(register(password: 'short')[RegisterField.password], 'Password must be at least 8 characters.');
      expect(register(password: '1234567')[RegisterField.password], 'Password must be at least 8 characters.');
      expect(register(password: '12345678'), isEmpty);
      expect(register(password: '\u{1F600}' * 8), isEmpty);
      // four emoji take eight UTF-16 units, but are only four characters
      expect(register(password: '\u{1F600}' * 4)[RegisterField.password], 'Password must be at least 8 characters.');
    });

    test('allows at most 72 bytes, not 72 characters', () {
      expect(register(password: 'a' * 72), isEmpty);
      expect(register(password: 'a' * 73)[RegisterField.password], contains('at most 72 bytes'));
      expect(register(password: '\u00e9' * 36), isEmpty);
      expect(register(password: '\u00e9' * 37)[RegisterField.password], contains('at most 72 bytes'));
    });

    test('wants the same password twice', () {
      expect(register(confirm: 'different')[RegisterField.confirm], 'The passwords do not match.');
      expect(register(confirm: 'blue-sky-1 ')[RegisterField.confirm], 'The passwords do not match.');
    });

    test('reports every problem at once', () {
      final errors = validateRegistration(username: '', email: '', alias: '', password: 'x', confirm: 'y');
      expect(errors.keys.toSet(), <RegisterField>{RegisterField.username, RegisterField.email, RegisterField.password, RegisterField.confirm});
    });
  });

  group('toRegisterBody', () {
    test('tidies the fields the way the server does', () {
      final body = toRegisterBody(username: '  Walter ', email: ' Walt@Example.COM ', alias: ' Heisenberg ', password: ' Pass word ');
      expect(body, <String, String>{
        'username': 'walter',
        'email': 'walt@example.com',
        'password': ' Pass word ',
        'alias': 'Heisenberg',
      });
    });

    test('leaves out an empty alias, so the server uses the username', () {
      final body = toRegisterBody(username: 'walter', email: 'w@e.co', alias: '   ', password: 'pppppppp');
      expect(body.containsKey('alias'), isFalse);
    });
  });
}
