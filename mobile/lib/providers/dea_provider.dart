import '../models/game.dart';
import '../services/api_service.dart';
import '../utils/dea.dart';
import 'safe_notifier.dart';

/// The DEA file: the current assessment, its history and the evidence. Each part loads and
/// fails on its own, so one broken request does not hide the others.
class DeaProvider extends SafeNotifier {
  DeaProvider(this._api, {this.historyLimit = 60});

  final ApiService _api;
  final int historyLimit;

  DeaThreat? _threat;
  List<DeaThreat>? _history;
  EvidenceFile? _evidence;
  String? _threatError;
  String? _historyError;
  String? _evidenceError;
  bool _loading = false;
  int _generation = 0;

  DeaThreat? get threat => _threat;

  /// Newest first, as the server sends it. Null until loaded.
  List<DeaThreat>? get history => _history;
  EvidenceFile? get evidence => _evidence;
  String? get threatError => _threatError;
  String? get historyError => _historyError;
  String? get evidenceError => _evidenceError;
  bool get loading => _loading;

  /// The history as chart points, oldest first.
  List<ThreatPoint> get series => buildThreatSeries(_history ?? const <DeaThreat>[]);

  Future<void> load() async {
    final generation = ++_generation;
    _loading = true;
    notifyListeners();

    Future<void> part(Future<void> Function() run, void Function(String? message) failed) async {
      try {
        await run();
        if (generation == _generation) failed(null);
      } on ApiException catch (failure) {
        if (generation == _generation) failed(failure.message);
      }
    }

    await Future.wait<void>(<Future<void>>[
      part(() async {
        final value = parseData(await _api.get('/dea/threat'), DeaThreat.fromJson);
        if (generation == _generation) _threat = value;
      }, (message) => _threatError = message),
      part(() async {
        final value = parseList(
          await _api.get('/dea/history', query: <String, Object?>{'limit': historyLimit}),
          DeaThreat.fromJson,
        );
        if (generation == _generation) _history = value;
      }, (message) => _historyError = message),
      part(() async {
        final value = parseData(await _api.get('/dea/evidence'), EvidenceFile.fromJson);
        if (generation == _generation) _evidence = value;
      }, (message) => _evidenceError = message),
    ]);

    if (generation != _generation) return;
    _loading = false;
    notifyListeners();
  }
}
