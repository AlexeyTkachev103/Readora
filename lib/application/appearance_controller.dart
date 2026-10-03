import 'package:flutter/foundation.dart';
import '../domain/appearance_store.dart';

class AppearanceController extends ChangeNotifier {
  AppearanceController({
    required this.store,
    AppAppearance initial = AppAppearance.system,
  }) : _value = initial;
  final AppearanceStore store;
  AppAppearance _value;
  bool _saving = false;
  AppAppearance get value => _value;
  bool get saving => _saving;

  Future<void> setAppearance(AppAppearance next) async {
    if (_saving || next == _value) return;
    _saving = true;
    notifyListeners();
    try {
      await store.writeAppearance(next);
      _value = next;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }
}
