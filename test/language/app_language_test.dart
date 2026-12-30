import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/language/app_language.dart';
import 'package:georeport/src/time/timer_notification_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('follows the device until a language is chosen', () async {
    expect(await AppLanguageStore().read(), AppLanguage.device);
  });

  test('every choice survives a restart', () async {
    for (final language in [
      AppLanguage.japanese,
      AppLanguage.english,
      AppLanguage.device,
    ]) {
      await AppLanguageStore().write(language);
      expect(await AppLanguageStore().read(), language);
    }
  });

  test('an unknown or unreadable value follows the device', () async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString('app.language', 'xx');
    expect(await AppLanguageStore().read(), AppLanguage.device);

    await prefs.setInt('app.language', 1);
    expect(await AppLanguageStore().read(), AppLanguage.device);
  });

  test('the timer notification takes the first language of the device that '
      'the app has', () {
    binding.platformDispatcher.localesTestValue = const [
      Locale('fr'),
      Locale('ja'),
    ];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(timerNotificationsProvider).pauseLabel, 'タイマーを一時停止');
  });

  test('the timer notification uses the chosen language', () async {
    final container = ProviderContainer(
      overrides: [
        initialAppLanguageProvider.overrideWithValue(AppLanguage.japanese),
      ],
    );
    addTearDown(container.dispose);
    String label() => container.read(timerNotificationsProvider).pauseLabel;
    final japanese = label();

    await container
        .read(appLanguageProvider.notifier)
        .choose(AppLanguage.english);

    expect(japanese, 'タイマーを一時停止');
    expect(label(), 'Pause timer');
  });
}
