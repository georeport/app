import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/connection_store.dart';
import 'package:georeport/src/errors/failure.dart';
import 'package:georeport/src/storage/documents.dart';
import 'package:georeport/src/storage/ios_storage.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const storageChannel = MethodChannel('georeport/storage');
  const keychain = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  late Directory support;
  late Directory folder;
  late List<String> steps;
  PlatformException? deleteError;
  PlatformException? excludeError;

  /// How often the folder cannot be looked up before it works.
  late int failures;
  late List<Duration> waits;

  setUp(() {
    support = Directory.systemTemp.createTempSync('ios-storage');
    folder = Directory('${support.path}/georeport');
    steps = [];
    waits = [];
    failures = 0;
    deleteError = excludeError = null;
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      steps.add('${call.method} ${call.arguments}');
      if (excludeError case final error?) {
        throw error;
      }
      return null;
    });
  });

  tearDown(() {
    for (final channel in [storageChannel, keychain]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    support.deleteSync(recursive: true);
  });

  /// One start of the app.
  IosStorage start() => IosStorage(
    wait: (delay) async => waits.add(delay),
    supportDirectory: () async =>
        failures-- > 0 ? throw const FileSystemException('not now') : support,
    deleteSignIns: () async {
      steps.add('delete sign-ins, folder there: ${folder.existsSync()}');
      if (deleteError case final error?) {
        throw error;
      }
    },
  );

  final exclude = startsWith('excludeFromBackup ');

  test('a new installation deletes sign-ins of an earlier one', () async {
    expect((await start().open()).path, folder.path);
    expect(folder.existsSync(), isTrue);
    expect(steps, [
      'delete sign-ins, folder there: false',
      'excludeFromBackup ${folder.path}',
    ]);
  });

  test('later starts keep sign-ins and files', () async {
    await start().open();
    final report = File('${folder.path}/report')..writeAsStringSync('unsent');
    steps.clear();

    await start().open();

    expect(steps, [exclude]);
    expect(report.readAsStringSync(), 'unsent');
  });

  test('is done once per start, however many ask', () async {
    final storage = start();
    await Future.wait([storage.open(), storage.open()]);
    await storage.open();
    expect(steps, hasLength(2));
  });

  test('tries again when sign-ins cannot be deleted', () async {
    deleteError = PlatformException(code: 'locked');
    final storage = start();
    await expectLater(storage.open(), throwsA(isA<IosStorageException>()));
    expect(folder.existsSync(), isFalse);

    deleteError = null;
    await storage.open();
    expect(folder.existsSync(), isTrue);
  });

  test('waits out a short failure', () async {
    failures = 3;
    expect((await start().open()).path, folder.path);
    expect(waits, hasLength(3));
  });

  test('names a refusal of the device a storage error', () {
    expect(
      Failure.of(const IosStorageException('locked')).kind,
      FailureKind.storage,
    );
  });

  test('a failure at the start does not hide the saved servers', () async {
    messenger.setMockMethodCallHandler(
      keychain,
      (call) async =>
          (call.arguments as Map)['key'] == 'georeport.connections' &&
              call.method == 'read'
          ? '[{"id":"a","label":"A","base_url":"https://a.example.org"}]'
          : null,
    );
    // The folder is there already: this is not a new installation.
    folder.createSync();
    failures = 3;
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [iosStorageProvider.overrideWithValue(start())],
    );
    addTearDown(container.dispose);

    final state = await container.read(connectionManagerProvider.future);

    expect(state.connections, hasLength(1));
    expect(
      (await container.read(documentsDirectoryProvider.future)).path,
      folder.path,
    );
  });

  test('deletes from the real secure storage before the first read', () async {
    messenger.setMockMethodCallHandler(keychain, (call) async {
      steps.add(call.method);
      return null;
    });
    final storage = IosStorage(supportDirectory: () async => support);
    await SecureSecretStore(ready: storage.open).read('a');
    expect(steps, ['deleteAll', exclude, 'read']);
  });

  test('works on without the native part', () async {
    messenger.setMockMethodCallHandler(storageChannel, null);
    expect((await start().open()).path, folder.path);
  });

  test('works on when iOS refuses to exclude the folder', () async {
    excludeError = PlatformException(code: 'failed');
    expect((await start().open()).path, folder.path);
  });

  group('sign-in details', () {
    test('wait until those of an earlier installation are gone', () async {
      final ready = Completer<void>();
      messenger.setMockMethodCallHandler(keychain, (call) async {
        steps.add(call.method);
        return null;
      });
      final read = SecureSecretStore(ready: () => ready.future).read('a');
      await pumpEventQueue();
      expect(steps, isEmpty);

      ready.complete();
      await read;
      expect(steps, ['read']);
    });

    test('are not read when that fails', () async {
      final store = SecureSecretStore(
        ready: () async => throw const FileSystemException('no folder'),
      );
      await expectLater(store.read('a'), throwsA(isA<SecretStoreException>()));
    });

    test('stay on this device', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final accessibility = <Object?>[];
      messenger.setMockMethodCallHandler(keychain, (call) async {
        final options = (call.arguments as Map)['options'] as Map;
        accessibility.add(options['accessibility']);
        return null;
      });
      final store = SecureSecretStore();
      await store.write('a', 'b');
      await store.read('a');
      await store.delete('a');
      expect(accessibility, List.filled(3, 'unlocked_this_device'));
    });
  });

  test('is used on iOS, by files and sign-ins alike', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    messenger.setMockMethodCallHandler(keychain, (call) async {
      steps.add(call.method);
      return null;
    });
    final container = ProviderContainer(
      overrides: [iosStorageProvider.overrideWithValue(start())],
    );
    addTearDown(container.dispose);

    await container.read(secretStoreProvider).read('a');
    expect(steps, ['delete sign-ins, folder there: false', exclude, 'read']);
    expect(
      (await container.read(documentsDirectoryProvider.future)).path,
      folder.path,
    );
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    test('the folder on ${platform.name}', () {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(iosStorageProvider),
        platform == TargetPlatform.iOS ? isA<IosStorage>() : isNull,
      );
    });
  }
}
