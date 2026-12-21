import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/providers/leaderboard_provider.dart';

import 'support/fixtures.dart' show Harness, refusal, reply;

Map<String, Object?> _board() => <String, Object?>{
      'players': 3,
      'max_territories': 10,
      'entries': <Object?>[
        <String, Object?>{'rank': 1, 'alias': 'Gus', 'empire': 'Los Pollos', 'territories': 10, 'clean_money': 900000, 'kingpin': true},
        <String, Object?>{'rank': 2, 'alias': 'Heisenberg', 'empire': 'Blue Sky', 'territories': 4, 'clean_money': 52000.5, 'kingpin': false},
      ],
    };

void main() {
  test('loads the board and the player rank', () async {
    final server = Harness((request) async {
      if (request.url.path.endsWith('/leaderboard/me')) return reply(<String, Object?>{'rank': 2, 'players': 3, 'hidden': false});
      return reply(_board());
    });
    final board = LeaderboardProvider(server.api);
    await board.load();

    expect(board.error, isNull);
    expect(board.entries, hasLength(2));
    expect(board.entries!.first.kingpin, isTrue);
    expect(board.entries!.last.cleanMoney, 52000.5);
    expect(board.maxTerritories, 10);
    expect(board.rank, 2);
    expect(board.players, 3);
    expect(board.hidden, isFalse);
  });

  test('a hidden player has no rank', () async {
    final server = Harness((request) async {
      if (request.url.path.endsWith('/leaderboard/me')) return reply(<String, Object?>{'rank': null, 'players': 2, 'hidden': true});
      return reply(_board());
    });
    final board = LeaderboardProvider(server.api);
    await board.load();
    expect(board.rank, isNull);
    expect(board.hidden, isTrue);
  });

  test('a failure is shown, and loading ends', () async {
    final server = Harness((request) async => refusal('the leaderboard is unavailable', status: 500));
    final board = LeaderboardProvider(server.api);
    await board.load();
    expect(board.error, isNotNull);
    expect(board.loading, isFalse);
  });
}
