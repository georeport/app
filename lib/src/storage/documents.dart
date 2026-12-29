import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'ios_storage.dart';

/// Null on other systems.
final iosStorageProvider = Provider<IosStorage?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? IosStorage()
      : null,
);

/// The app's private directory, which holds the outbox, the caches and the
/// timers; a provider so tests can point it at a temporary one.
///
/// A failure is reported at once, and the next attempt follows by itself, with
/// everything that depends on it. The usual retries end after a few attempts
/// and would leave the app without storage until it is restarted.
final documentsDirectoryProvider = FutureProvider<Directory>(
  retry: (_, _) => null,
  (ref) async {
    try {
      return await (ref.watch(iosStorageProvider)?.open() ??
          getApplicationDocumentsDirectory());
    } on Object {
      final next = Timer(const Duration(seconds: 3), ref.invalidateSelf);
      ref.onDispose(next.cancel);
      rethrow;
    }
  },
);
