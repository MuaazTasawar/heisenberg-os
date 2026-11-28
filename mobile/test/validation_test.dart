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

  group('clampEffort', () {
    test('keeps values inside the range', () {
      expect(clampEffort(0, min: 1, max: 10), 1.0);
      expect(clampEffort(-5, min: 1, max: 10), 1.0);
      expect(clampEffort(11, min: 1, max: 10), 10.0);
      expect(clampEffort(1, min: 1, max: 10), 1.0);
      expect(clampEffort(10, min: 1, max: 10), 10.0);
    });

    test('rounds to two decimals', () {
      expect(clampEffort(8.333333, min: 1, max: 10), 8.33);
      expect(clampEffort(8.336, min: 1, max: 10), 8.34);
    });

    test('falls back to the minimum for values that are not numbers', () {
      expect(clampEffort(double.nan, min: 1, max: 10), 1.0);
      expect(clampEffort(double.infinity, min: 1, max: 10), 1.0);
    });
  });

  group('normalizeName', () {
    test('trims and collapses white space', () {
      expect(normalizeName('  Los   Pollos \t Hermanos \n'), 'Los Pollos Hermanos');
      expect(normalizeName('   '), '');
    });
  });

  group('validateFront', () {
    const types = <String>['restaurant', 'car_wash'];

    Map<FrontField, String> check(String name, [String type = 'car_wash']) => validateFront(name: name, type: type, validTypes: types);

    test('accepts a good front', () {
      expect(check('Vamonos Pest', 'restaurant'), isEmpty);
    });

    test('asks for a name and a type', () {
      final errors = check('   ', '');
      expect(errors[FrontField.name], 'Give the front a name.');
      expect(errors[FrontField.type], 'Pick a type of business.');
    });

    test('checks the length after white space is collapsed', () {
      expect(check('a')[FrontField.name], 'The name must be 2-40 characters.');
      expect(check('ab')[FrontField.name], isNull);
      expect(check('a' * 40)[FrontField.name], isNull);
      expect(check('a' * 41)[FrontField.name], 'The name must be 2-40 characters.');
      expect(check('a      b')[FrontField.name], isNull);
    });

    test('counts characters, not UTF-16 units', () {
      expect(check('\u{1F600}' * 40)[FrontField.name], isNull);
    });

    test('rejects angle brackets and control characters', () {
      const message = 'The name cannot contain < or > or control characters.';
      expect(check('<b>Shop</b>')[FrontField.name], message);
      expect(check('Shop\u0007x')[FrontField.name], message);
    });

    test('rejects a type that is not offered', () {
      expect(check('Shop', 'lab')[FrontField.type], 'Pick one of the listed types.');
    });
  });

  group('parseAmount', () {
    test('reads dollars, commas and cents', () {
      expect(parseAmount('5000'), 5000.0);
      expect(parseAmount('\$1,234.50'), 1234.5);
      expect(parseAmount(' \$ 1,000 '), 1000.0);
      expect(parseAmount('0.5'), 0.5);
      expect(parseAmount('12.3'), 12.3);
      expect(parseAmount('1,000,000'), 1000000.0);
    });

    test('rejects everything else', () {
      for (final text in <String>['', 'abc', '-5', '1.234', '1e3', '1.', '.5', '12 34', '\$\$5', 'NaN']) {
        expect(parseAmount(text), isNull, reason: text);
      }
    });
  });

  group('validateLaunder', () {
    Map<LaunderField, String> check(String amount, int? frontId, {List<int> open = const <int>[3]}) {
      return validateLaunder(amount: amount, frontId: frontId, min: 100, dirty: 5000, openFrontIds: open);
    }

    test('accepts an amount between the minimum and the dirty money', () {
      expect(check('100', 3), isEmpty);
      expect(check('5,000', 3), isEmpty);
    });

    test('explains what is wrong with the amount', () {
      expect(check('x', 3)[LaunderField.amount], 'Enter an amount in dollars, for example 5000.');
      expect(check('99.99', 3)[LaunderField.amount], 'The minimum transfer is \$100.');
      expect(check('5000.01', 3)[LaunderField.amount], 'You only have \$5,000 in dirty money.');
    });

    test('needs one of the open fronts', () {
      expect(check('500', null)[LaunderField.front], 'Choose which front business to use.');
      expect(check('500', 9)[LaunderField.front], 'Choose one of your open front businesses.');
      expect(check('500', 3, open: const <int>[])[LaunderField.front], 'Choose one of your open front businesses.');
    });
  });

  group('validateConsult', () {
    Map<ConsultField, String> check({String charge = 'Possession', String evidence = '', String context = ''}) {
      return validateConsult(charge: charge, evidence: evidence, context: context);
    }

    test('needs a charge', () {
      expect(check(charge: '  '), <ConsultField, String>{ConsultField.charge: 'Describe the charge.'});
    });

    test('accepts the limits and rejects one more', () {
      expect(check(charge: 'c' * 200, evidence: 'e' * 2000, context: 'x' * 2000), isEmpty);
      final errors = check(charge: 'c' * 201, evidence: 'e' * 2001, context: 'x' * 2001);
      expect(errors[ConsultField.charge], 'The charge must be at most 200 characters.');
      expect(errors[ConsultField.evidence], 'The evidence must be at most 2000 characters.');
      expect(errors[ConsultField.context], 'Your situation must be at most 2000 characters.');
    });

    test('does not count the white space around the text', () {
      expect(check(charge: '  ${'c' * 200}  '), isEmpty);
      expect(check(evidence: '  ${'e' * 2000}  '), isEmpty);
      expect(check(context: '  ${'x' * 2000}  '), isEmpty);
    });
  });
}
