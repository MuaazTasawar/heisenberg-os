import '../models/game.dart';
import '../services/api_service.dart';
import 'safe_notifier.dart';

/// Asking Saul for advice, and the player's case files (paged, newest first).
class LegalProvider extends SafeNotifier {
  LegalProvider(this._api, {this.pageSize = 10});

  final ApiService _api;
  final int pageSize;

  List<LegalCase> _items = const <LegalCase>[];
  int _total = 0;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _generation = 0;

  List<LegalCase> get items => _items;
  int get total => _total;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  String? get error => _error;
  bool get hasMore => _items.length < _total;

  Map<String, Object?> _query(int offset) => <String, Object?>{'limit': pageSize, 'offset': offset};

  /// Loads the first page again. Only the newest call counts if several overlap.
  Future<void> reload() async {
    final generation = ++_generation;
    _loading = true;
    _loadingMore = false;
    _error = null;
    notifyListeners();
    try {
      final page = parseData(
        await _api.get('/legal/cases', query: _query(0)),
        (json) => Page<LegalCase>.fromJson(json, LegalCase.fromJson),
      );
      if (generation != _generation) return;
      _items = page.items;
      _total = page.total;
    } on ApiException catch (failure) {
      if (generation != _generation) return;
      _error = failure.message;
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (_loading || _loadingMore || !hasMore) return;
    final generation = _generation;
    _loadingMore = true;
    _error = null;
    notifyListeners();
    try {
      final page = parseData(
        await _api.get('/legal/cases', query: _query(_items.length)),
        (json) => Page<LegalCase>.fromJson(json, LegalCase.fromJson),
      );
      if (generation != _generation) return;
      _items = <LegalCase>[..._items, ...page.items];
      _total = page.total;
    } on ApiException catch (failure) {
      if (generation != _generation) return;
      _error = failure.message;
    }
    _loadingMore = false;
    notifyListeners();
  }

  /// Saul thinks for as long as the server lets him (at most 120 seconds). Giving up earlier would
  /// show an error for a consultation that the server still finishes and stores.
  static const Duration consultTimeout = Duration(seconds: 130);

  /// Asks Saul. Empty optional parts are left out. Throws [ApiException] with Saul's own words
  /// when he cannot be reached (for example "Saul is not available (no API key configured)").
  Future<LegalCase> consult({required String charge, String evidence = '', String situation = ''}) async {
    final trimmedEvidence = evidence.trim();
    final trimmedSituation = situation.trim();
    final saved = parseData(
      await _api.post(
        '/legal/consult',
        <String, Object?>{
          'charge': charge.trim(),
          if (trimmedEvidence.isNotEmpty) 'evidence': trimmedEvidence,
          if (trimmedSituation.isNotEmpty) 'player_context': trimmedSituation,
        },
        consultTimeout,
      ),
      LegalCase.fromJson,
    );
    await reload();
    return saved;
  }
}
