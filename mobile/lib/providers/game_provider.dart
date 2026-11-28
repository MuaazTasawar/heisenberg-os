import '../models/game.dart';
import '../services/api_service.dart';
import 'safe_notifier.dart';

/// The player's empire, the game rules, the DEA's latest assessment and the latest legal cases,
/// plus everything the player can do to the empire (cook, claim territory, open and close fronts).
///
/// Actions throw [ApiException] with a message for the player; the screen that asked shows it.
/// Loading never throws: a failure keeps the last known numbers and sets [error].
class GameProvider extends SafeNotifier {
  GameProvider(this._api);

  final ApiService _api;

  GameState? _state;
  String? _error;
  bool _loading = false;
  int _generation = 0;
  List<FrontType>? _frontTypes;

  GameState? get state => _state;
  Empire? get empire => _state?.empire;
  Rules? get rules => _state?.rules;
  DeaThreat? get threat => _state?.threat;
  List<LegalCase> get cases => _state?.cases ?? const <LegalCase>[];

  /// Why the last load failed, in words for the player. Null after a successful load.
  String? get error => _error;
  bool get loading => _loading;

  /// Loads everything again. Only the newest call counts if several overlap.
  Future<void> load() async {
    final generation = ++_generation;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final next = parseData(await _api.get('/game/state'), GameState.fromJson);
      if (generation != _generation) return;
      _state = next;
    } on ApiException catch (failure) {
      if (generation != _generation) return;
      _error = failure.message;
    }
    _loading = false;
    notifyListeners();
  }

  Future<CookResult> cook(double effort) async {
    final result = parseData(await _api.post('/empire/cook', <String, Object?>{'effort': effort}), CookResult.fromJson);
    await load();
    return result;
  }

  Future<Empire> claimTerritory() async {
    final empire = parseData(await _api.post('/empire/territory', <String, Object?>{}), Empire.fromJson);
    await load();
    return empire;
  }

  /// What a batch at [effort] would bring. Not stored: the screen asks as the slider settles.
  Future<CookAdvice> advice(double effort) async {
    return parseData(await _api.get('/empire/advice', query: <String, Object?>{'effort': effort}), CookAdvice.fromJson);
  }

  /// The kinds of front business the server offers (kept once loaded).
  Future<List<FrontType>> frontTypes() async {
    final known = _frontTypes;
    if (known != null) return known;
    final loaded = parseList(await _api.get('/empire/front-types'), FrontType.fromJson);
    _frontTypes = loaded;
    return loaded;
  }

  Future<FrontBusiness> openFront({required String name, required String type}) async {
    final front = parseData(
      await _api.post('/empire/front', <String, Object?>{'name': name, 'type': type}),
      FrontBusiness.fromJson,
    );
    await load();
    return front;
  }

  Future<FrontBusiness> closeFront(int id) async {
    final front = parseData(await _api.delete('/empire/front/$id'), FrontBusiness.fromJson);
    await load();
    return front;
  }
}
