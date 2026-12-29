import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/connection_store.dart';
import 'package:georeport/src/storage/documents.dart';
import 'package:georeport/src/storage/ios_storage.dart';

class _FailingStorage extends IosStorage {
  _FailingStorage(this.folder);

  final Directory folder;
  bool fails = true;

  @override
  Future<Directory> open() async =>
      fails ? throw const FileSystemException('full') : folder;
}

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

  setUp(() {
    support = Directory.systemTemp.createTempSync('ios-storage');
    folder = Directory('${support.path}/georeport');
    steps = [];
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
    supportDirectory: () async => support,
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

  testWidgets('files work again without a restart after failures', (
    tester,
  ) async {
    final storage = _FailingStorage(support);
    final container = ProviderContainer(
      overrides: [iosStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    // Something that keeps its files there, as the outbox does.
    final files = FutureProvider(
      retry: (_, _) => null,
      (ref) async =>
          (await ref.watch(documentsDirectoryProvider.future)).listSync(),
    );
    container.listen(files, (_, _) {});
    await tester.pump(const Duration(minutes: 1));
    expect(container.read(files).error, isA<FileSystemException>());

    storage.fails = false;
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(container.read(files).value, isEmpty);
  });

  testWidgets('a failure is reported to who asks once, without waiting', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        iosStorageProvider.overrideWithValue(_FailingStorage(support)),
      ],
    );
    await expectLater(
      container.read(documentsDirectoryProvider.future),
      throwsA(isA<FileSystemException>()),
    );
    container.dispose();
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
