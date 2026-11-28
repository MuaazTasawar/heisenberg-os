import '../models/game.dart';
import '../services/api_service.dart';
import 'safe_notifier.dart';

/// Laundering money, and the ledger of every transfer (paged, newest first).
class LedgerProvider extends SafeNotifier {
  LedgerProvider(this._api, {this.pageSize = 10});

  final ApiService _api;
  final int pageSize;

  List<Transaction> _items = const <Transaction>[];
  int _total = 0;
  bool _flaggedOnly = false;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _generation = 0;

  List<Transaction> get items => _items;
  int get total => _total;
  bool get flaggedOnly => _flaggedOnly;

  /// True while the first page is loading.
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  String? get error => _error;

  /// Whether the server has more transfers than are shown.
  bool get hasMore => _items.length < _total;

  Map<String, Object?> _query(int offset) => <String, Object?>{
        'limit': pageSize,
        'offset': offset,
        if (_flaggedOnly) 'flagged': true,
      };

  /// Loads the first page again. Only the newest call counts if several overlap.
  Future<void> reload() async {
    final generation = ++_generation;
    _loading = true;
    _loadingMore = false;
    _error = null;
    notifyListeners();
    try {
      final page = parseData(
        await _api.get('/transactions', query: _query(0)),
        (json) => Page<Transaction>.fromJson(json, Transaction.fromJson),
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

  /// Adds the next page below the ones shown.
  Future<void> loadMore() async {
    if (_loading || _loadingMore || !hasMore) return;
    final generation = _generation;
    _loadingMore = true;
    _error = null;
    notifyListeners();
    try {
      final page = parseData(
        await _api.get('/transactions', query: _query(_items.length)),
        (json) => Page<Transaction>.fromJson(json, Transaction.fromJson),
      );
      if (generation != _generation) return;
      _items = <Transaction>[..._items, ...page.items];
      _total = page.total;
    } on ApiException catch (failure) {
      if (generation != _generation) return;
      _error = failure.message;
    }
    _loadingMore = false;
    notifyListeners();
  }

  /// Shows only the transfers that became evidence (or all of them again).
  Future<void> setFlaggedOnly(bool value) async {
    if (value == _flaggedOnly) return;
    _flaggedOnly = value;
    await reload();
  }

  /// Sends [amount] dollars of dirty money through the front [frontId], then reloads the ledger.
  /// Throws [ApiException] with a message for the player when the server says no.
  Future<LaunderResult> launder({required double amount, required int frontId}) async {
    final result = parseData(
      await _api.post('/launder', <String, Object?>{'amount': amount, 'business_id': frontId}),
      LaunderResult.fromJson,
    );
    await reload();
    return result;
  }
}
