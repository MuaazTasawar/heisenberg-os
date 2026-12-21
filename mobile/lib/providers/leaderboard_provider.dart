import '../services/api_service.dart';
import 'safe_notifier.dart';

double _num(Object? value) => value is num ? value.toDouble() : 0;
int _int(Object? value) => value is num ? value.toInt() : 0;

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.alias,
    required this.empire,
    required this.territories,
    required this.cleanMoney,
    required this.kingpin,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) => LeaderboardEntry(
        rank: _int(json['rank']),
        alias: json['alias'] is String ? json['alias'] as String : '',
        empire: json['empire'] is String ? json['empire'] as String : '',
        territories: _int(json['territories']),
        cleanMoney: _num(json['clean_money']),
        kingpin: json['kingpin'] == true,
      );

  final int rank;
  final String alias;
  final String empire;
  final int territories;
  final double cleanMoney;

  /// Holds every territory there is.
  final bool kingpin;
}

/// The public leaderboard and the player's own rank.
class LeaderboardProvider extends SafeNotifier {
  LeaderboardProvider(this._api);

  final ApiService _api;

  List<LeaderboardEntry>? _entries;
  int _maxTerritories = 10;
  int? _rank;
  int _players = 0;
  bool _hidden = false;
  String? _error;
  bool _loading = false;

  /// Null until loaded.
  List<LeaderboardEntry>? get entries => _entries;
  int get maxTerritories => _maxTerritories;

  /// Null while the player is hidden from the leaderboard.
  int? get rank => _rank;
  int get players => _players;
  bool get hidden => _hidden;
  String? get error => _error;
  bool get loading => _loading;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final results = await Future.wait<Object?>(<Future<Object?>>[_api.get('/leaderboard'), _api.get('/leaderboard/me')]);
      final board = dataMap(results[0]);
      final me = dataMap(results[1]);
      final rows = board['entries'];
      _entries = rows is List
          ? rows.whereType<Map<String, dynamic>>().map(LeaderboardEntry.fromJson).toList()
          : <LeaderboardEntry>[];
      _maxTerritories = _int(board['max_territories']);
      _rank = me['rank'] is num ? (me['rank'] as num).toInt() : null;
      _players = _int(me['players']);
      _hidden = me['hidden'] == true;
    } on ApiException catch (failure) {
      _error = failure.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
