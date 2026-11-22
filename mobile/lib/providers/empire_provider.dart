import 'package:flutter/foundation.dart';

import '../services/api_service.dart';

/// The player's empire and the DEA's assessment, for the screens that have not been rebuilt yet.
class EmpireProvider extends ChangeNotifier {
  EmpireProvider(this._api);

  final ApiService _api;

  Map<String, dynamic>? empire;
  Map<String, dynamic>? threat;

  /// Why the last request failed, in words for the player.
  String? error;

  Future<void> loadState() async {
    // The previous player's numbers must never show for the next one. Nobody is told yet:
    // this is called while a screen is being built.
    empire = null;
    threat = null;
    error = null;
    try {
      final data = dataMap(await _api.get('/game/state'));
      empire = _mapOrNull(data['empire']);
      threat = _mapOrNull(data['dea_threat']);
    } on ApiException catch (failure) {
      error = failure.message;
    }
    notifyListeners();
  }

  Future<void> cook(double effort) async {
    error = null;
    try {
      final data = dataMap(await _api.post('/empire/cook', <String, Object?>{'effort': effort}));
      empire = _mapOrNull(data['empire']) ?? empire;
    } on ApiException catch (failure) {
      error = failure.message;
    }
    notifyListeners();
  }

  static Map<String, dynamic>? _mapOrNull(Object? value) => value is Map<String, dynamic> ? value : null;
}
