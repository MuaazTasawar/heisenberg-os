import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/providers/safe_notifier.dart';

void main() {
  test('tells its listeners as a ChangeNotifier does', () {
    final notifier = SafeNotifier();
    var heard = 0;
    notifier.addListener(() => heard++);
    notifier.notifyListeners();
    notifier.notifyListeners();
    expect(heard, 2);
    expect(notifier.isDisposed, isFalse);
  });

  test('can be told to notify after it was disposed of, and then does nothing', () {
    final notifier = SafeNotifier();
    var heard = 0;
    notifier.addListener(() => heard++);
    notifier.dispose();
    expect(notifier.isDisposed, isTrue);
    notifier.notifyListeners(); // a late result from a request that was still on its way
    expect(heard, 0);
  });
}
