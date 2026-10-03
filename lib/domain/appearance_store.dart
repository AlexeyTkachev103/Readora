enum AppAppearance { system, light, dark }

abstract interface class AppearanceStore {
  Future<AppAppearance> readAppearance();
  Future<void> writeAppearance(AppAppearance appearance);
}

class MemoryAppearanceStore implements AppearanceStore {
  AppAppearance value = AppAppearance.system;
  @override
  Future<AppAppearance> readAppearance() async => value;
  @override
  Future<void> writeAppearance(AppAppearance appearance) async =>
      value = appearance;
}
