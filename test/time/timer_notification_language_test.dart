import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/language/app_language.dart';
import 'package:georeport/src/time/timer_notification_sync.dart';
import 'package:georeport/src/time/timer_store.dart';
import 'package:georeport/src/time/timers_notifier.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('a language change renews the notification of a running timer, without '
      'asking for the permission again', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (call) async {
            calls.add(call);
            return true;
          },
        );
    final root = Directory.systemTemp.createTempSync('timer_language_test');
    addTearDown(() => root.deleteSync(recursive: true));
    final container = ProviderContainer(
      overrides: [
        initialAppLanguageProvider.overrideWithValue(AppLanguage.japanese),
        timerStoreProvider.overrideWith(
          (ref) async => TimerStore(File('${root.path}/timers.json')),
        ),
      ],
    );
    addTearDown(container.dispose);
    List<Map<Object?, Object?>> of(String method) => [
      for (final call in calls)
        if (call.method == method) call.arguments as Map<Object?, Object?>,
    ];

    container.listen(timerNotificationSyncProvider, (_, _) {});
    await container
        .read(timersProvider.notifier)
        .start(connectionId: 'a', issueId: 1, projectId: 4, subject: 'Fence');
    await pumpEventQueue();
    expect(of('createNotificationChannel').last['name'], '実行中のタイマー');

    calls.clear();
    await container
        .read(appLanguageProvider.notifier)
        .choose(AppLanguage.english);
    await pumpEventQueue();

    expect(of('createNotificationChannel').single['name'], 'Running timer');
    expect(of('show').single.toString(), contains('Pause timer'));
    expect(
      calls.map((call) => call.method),
      isNot(contains('requestNotificationsPermission')),
    );
  });
}
