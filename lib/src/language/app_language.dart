import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The language of the app's own texts. Names, descriptions and messages
/// from a server stay as the server sends them.
enum AppLanguage {
  /// Follows the device, which is the default.
  device(null),
  japanese(Locale('ja')),
  english(Locale('en'));

  const AppLanguage(this.locale);

  final Locale? locale;
}

/// Remembers the choice on this device, for all connections.
class AppLanguageStore {
  AppLanguageStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  static const _key = 'app.language';

  final SharedPreferencesAsync _prefs;

  /// Unknown or unreadable values follow the device: a setting must not keep
  /// the app from starting.
  Future<AppLanguage> read() async {
    try {
      final code = await _prefs.getString(_key);
      return AppLanguage.values
              .where((language) => language.locale?.languageCode == code)
              .firstOrNull ??
          AppLanguage.device;
    } on Object {
      return AppLanguage.device;
    }
  }

  Future<void> write(AppLanguage language) {
    final code = language.locale?.languageCode;
    return code == null ? _prefs.remove(_key) : _prefs.setString(_key, code);
  }
}

final appLanguageStoreProvider = Provider<AppLanguageStore>(
  (ref) => AppLanguageStore(),
);

/// The stored choice at the start. `main` reads it before the first frame, so
/// that the app never shows a moment of the other language.
final initialAppLanguageProvider = Provider<AppLanguage>(
  (ref) => AppLanguage.device,
);

final appLanguageProvider = NotifierProvider<AppLanguageNotifier, AppLanguage>(
  AppLanguageNotifier.new,
);

class AppLanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => ref.watch(initialAppLanguageProvider);

  Future<void> choose(AppLanguage language) async {
    state = language;
    try {
      await ref.read(appLanguageStoreProvider).write(language);
    } on Exception {
      // Used for now; the next start has the earlier choice.
    }
  }
}
