import 'package:flutter/foundation.dart';

/// A [ChangeNotifier] that can be told about a result after it has been disposed of, without
/// complaint. Providers are thrown away when the player signs out, while requests they started
/// may still be on their way.
class SafeNotifier extends ChangeNotifier {
  bool _disposed = false;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
