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
}
