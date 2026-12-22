import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/main.dart';

import 'support/fixtures.dart' show Harness, gameStateJson, reply;

// Smoke tests for the whole app with a pretend server. They use explicit pump() calls: a
// CircularProgressIndicator on screen never lets pumpAndSettle finish.

Harness _server({List<String>? seen}) {
  return Harness((request) async {
    final route = '${request.method} ${request.url.path}';
    seen?.add(route);
    switch (route) {
      case 'POST /api/v1/auth/login':
        return reply(<String, Object?>{
          'token': 'jwt',
          'expires_at': '2026-11-30T00:00:00Z',
          'user': <String, Object?>{'username': 'walter', 'email': 'walter@example.com', 'alias': 'Heisenberg'},
        });
      case 'POST /api/v1/auth/logout':
        return reply(null);
      case 'GET /api/v1/game/state':
        return reply(gameStateJson());
      case 'POST /api/v1/auth/password-reset':
        return reply(null, status: 202);
      case 'DELETE /api/v1/auth/account':
        return reply(null);
      case 'GET /api/v1/leaderboard':
        return reply(<String, Object?>{
          'players': 1,
          'max_territories': 10,
          'entries': <Object?>[
            <String, Object?>{'rank': 1, 'alias': 'Gus', 'empire': 'Los Pollos', 'territories': 10, 'clean_money': 900000, 'kingpin': true},
          ],
        });
      case 'GET /api/v1/leaderboard/me':
        return reply(<String, Object?>{'rank': 1, 'players': 1, 'hidden': false});
    }
    return reply(null, status: 404);
  }, token: null);
}

Future<void> _boot(WidgetTester tester, Harness server) async {
  await tester.pumpWidget(HeisenbergApp(api: server.api));
  // The splash screen waits a moment so the title is seen.
  await tester.pump(const Duration(seconds: 1));
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _signIn(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).at(0), 'walter@example.com');
  await tester.enterText(find.byType(TextField).at(1), 'secret-password');
  await tester.tap(find.text('I AM THE DANGER'));
  await _settle(tester);
}

void main() {
  testWidgets('starts at the sign-in screen when nobody is signed in', (tester) async {
    final server = _server();
    await _boot(tester, server);

    expect(find.text('SAY MY NAME'), findsOneWidget);
    expect(find.text('I AM THE DANGER'), findsOneWidget);
    expect(server.requests, isEmpty);
  });

  testWidgets('an empty sign-in form shows what is missing and sends nothing', (tester) async {
    final server = _server();
    await _boot(tester, server);

    await tester.tap(find.text('I AM THE DANGER'));
    await tester.pump();

    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(server.requests, isEmpty);
  });

  testWidgets('signing in shows the dashboard with the empire', (tester) async {
    final seen = <String>[];
    final server = _server(seen: seen);
    await _boot(tester, server);

    await _signIn(tester);

    expect(find.text('HEISENBERG OS'), findsOneWidget);
    expect(find.text('Dirty money'), findsOneWidget);
    expect(find.text('Clean money'), findsOneWidget);
    expect(seen, contains('POST /api/v1/auth/login'));
    expect(seen, contains('GET /api/v1/game/state'));
  });

  testWidgets('signing out returns to the sign-in screen', (tester) async {
    final server = _server();
    await _boot(tester, server);
    await _signIn(tester);
    expect(find.text('Dirty money'), findsOneWidget);

    await tester.tap(find.byTooltip('Sign out'));
    await _settle(tester);

    expect(find.text('SAY MY NAME'), findsOneWidget);
    expect(find.text('Dirty money'), findsNothing);
  });

  testWidgets('a forgotten password is reset by email', (tester) async {
    final seen = <String>[];
    final server = _server(seen: seen);
    await _boot(tester, server);

    await tester.tap(find.text('Forgot your password?'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'walter@example.com');
    await tester.tap(find.text('SEND THE RESET LINK'));
    await _settle(tester);

    expect(find.text('CHECK YOUR INBOX'), findsOneWidget);
    expect(seen, contains('POST /api/v1/auth/password-reset'));
  });

  testWidgets('the leaderboard lists the empires and the player rank', (tester) async {
    final seen = <String>[];
    final server = _server(seen: seen);
    await _boot(tester, server);
    await _signIn(tester);

    // The dashboard is a lazy list; the grid of tiles inside it scrolls too, so name the outer one.
    final dashboard = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Leaderboard'), 200, scrollable: dashboard);
    await tester.pump();
    await tester.tap(find.text('Leaderboard'));
    await _settle(tester);

    expect(seen, containsAll(<String>['GET /api/v1/leaderboard', 'GET /api/v1/leaderboard/me']));
    expect(find.text('Gus'), findsOneWidget);
    expect(find.text('#1'), findsNothing); // part of a rich text
    expect(find.textContaining('of 1 empires', findRichText: true), findsOneWidget);
  });

  testWidgets('a player with two-factor sign-in enters a code', (tester) async {
    final codes = <String>[];
    final server = Harness((request) async {
      switch ('${request.method} ${request.url.path}') {
        case 'POST /api/v1/auth/login':
          return reply(<String, Object?>{'two_factor_required': true, 'challenge': 'signed'});
        case 'POST /api/v1/auth/login/2fa':
          codes.add(request.body);
          return reply(<String, Object?>{
            'token': 'jwt',
            'user': <String, Object?>{'username': 'walter', 'email': 'walter@example.com', 'alias': 'Heisenberg'},
          });
        case 'GET /api/v1/game/state':
          return reply(gameStateJson());
      }
      return reply(null, status: 404);
    }, token: null);
    await _boot(tester, server);
    await _signIn(tester);

    expect(find.text('SECOND LOCK'), findsOneWidget);
    await tester.tap(find.text('SIGN IN'));
    await tester.pump();
    expect(find.text('Enter the code.'), findsOneWidget);
    expect(codes, isEmpty);

    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.tap(find.text('SIGN IN'));
    await _settle(tester);
    expect(codes.single, allOf(contains('signed'), contains('123456')));
    expect(find.text('Dirty money'), findsOneWidget);
    expect(find.text('SECOND LOCK'), findsNothing);
  });

  testWidgets('two-factor sign-in is set up from the account screen', (tester) async {
    final server = Harness((request) async {
      switch ('${request.method} ${request.url.path}') {
        case 'POST /api/v1/auth/login':
          return reply(<String, Object?>{
            'token': 'jwt',
            'user': <String, Object?>{'username': 'walter', 'email': 'walter@example.com', 'alias': 'Heisenberg', 'email_unverified': true},
          });
        case 'GET /api/v1/game/state':
          return reply(gameStateJson());
        case 'POST /api/v1/auth/verify-email/resend':
          return reply(null, status: 202);
        case 'POST /api/v1/auth/2fa/setup':
          return reply(<String, Object?>{'secret': 'ABCDEFGH', 'otpauth_url': 'otpauth://totp/x'});
        case 'POST /api/v1/auth/2fa/enable':
          return reply(<String, Object?>{'recovery_codes': <String>['AAAABBBB-CCCCDDDD']});
      }
      return reply(null, status: 404);
    }, token: null);
    await _boot(tester, server);
    await _signIn(tester);
    await tester.tap(find.byTooltip('Account'));
    await _settle(tester);

    expect(find.text('VERIFY YOUR EMAIL'), findsOneWidget);
    await tester.tap(find.text('Send it again'));
    await _settle(tester);
    expect(find.text('A new link is on its way.'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Set it up'), 100, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Set it up'));
    await _settle(tester);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Enter your password.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'secret-password');
    await tester.tap(find.text('Continue'));
    await _settle(tester);
    expect(find.text('ABCDEFGH'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Turn it on'));
    await _settle(tester);
    expect(find.text('AAAABBBB-CCCCDDDD'), findsOneWidget);
    await tester.tap(find.text('I have saved them'));
    await _settle(tester);
    expect(find.text('Turn it off'), findsOneWidget);
  });

  testWidgets('the account can be deleted from inside the app', (tester) async {
    final seen = <String>[];
    final server = _server(seen: seen);
    await _boot(tester, server);
    await _signIn(tester);

    await tester.tap(find.byTooltip('Account'));
    await _settle(tester);
    expect(find.text('walter@example.com'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Delete my account'), 100, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('Delete my account'));
    await tester.pump();
    await tester.tap(find.text('Delete my account'));
    await _settle(tester);
    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(seen, isNot(contains('DELETE /api/v1/auth/account')));

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'secret-password');
    await tester.tap(find.text('Delete'));
    await _settle(tester);

    expect(seen, contains('DELETE /api/v1/auth/account'));
    expect(find.text('SAY MY NAME'), findsOneWidget);
    expect(find.text('Your account and everything in it was deleted.'), findsOneWidget);
  });
}
