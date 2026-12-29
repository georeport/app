import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Where the app keeps its files on iOS: one folder that iOS is asked to leave
/// out of backups. On Android, the backup rules of the app do this.
///
/// The folder is also how a new installation is noticed. iOS deletes the files
/// together with the app, but not the Keychain, so without the folder any
/// sign-in found there is from an earlier installation and is deleted.
class IosStorage {
  IosStorage({
    Future<Directory> Function()? supportDirectory,
    Future<void> Function()? deleteSignIns,
  }) : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _deleteSignIns = deleteSignIns ?? const FlutterSecureStorage().deleteAll;

  static const _channel = MethodChannel('georeport/storage');

  final Future<Directory> Function() _supportDirectory;
  final Future<void> Function() _deleteSignIns;

  Future<Directory>? _opened;

  /// The folder. Nothing may read or write a sign-in before this is done.
  ///
  /// After a failure the next call tries again.
  Future<Directory> open() async {
    final opened = _opened ??= _open();
    try {
      return await opened;
    } on Object {
      if (_opened == opened) {
        _opened = null;
      }
      rethrow;
    }
  }

  Future<Directory> _open() async {
    final support = await _supportDirectory();
    final folder = Directory('${support.path}/georeport');
    // Throws when iOS does not say, so that a sign-in is only deleted when
    // the folder is really missing.
    if (!await folder.exists()) {
      // In this order: if the app stops in between, the next start deletes
      // again.
      await _deleteSignIns();
      await folder.create(recursive: true);
    }
    try {
      await _channel.invokeMethod<void>('excludeFromBackup', folder.path);
    } on PlatformException catch (error) {
      // The app stays usable, and the next start tries again.
      debugPrint('Could not exclude the files from backups: $error');
    }
    return folder;
  }
}
