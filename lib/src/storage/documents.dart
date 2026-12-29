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
final documentsDirectoryProvider = FutureProvider<Directory>(
  (ref) =>
      ref.watch(iosStorageProvider)?.open() ??
      getApplicationDocumentsDirectory(),
);
