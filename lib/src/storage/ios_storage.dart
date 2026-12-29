import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// The storage of the device refused something other than file access.
class IosStorageException implements Exception {
  const IosStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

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
    Future<void> Function(Duration)? wait,
  }) : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _deleteSignIns = deleteSignIns ?? const FlutterSecureStorage().deleteAll,
       _wait = wait ?? Future<void>.delayed;

  static const _channel = MethodChannel('georeport/storage');

  final Future<Directory> Function() _supportDirectory;
  final Future<void> Function() _deleteSignIns;
  final Future<void> Function(Duration) _wait;

  static const _retryDelays = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
  ];

  Future<Directory>? _opened;

  /// The folder. Nothing may read or write a sign-in before this is done.
  ///
  /// Files and sign-ins both wait for this, so a short failure is waited out
  /// here, where neither notices. After a longer one the next call tries again.
  Future<Directory> open() async {
    final opened = _opened ??= _openWithRetries();
    try {
      return await opened;
    } on Object {
      if (_opened == opened) {
        _opened = null;
      }
      rethrow;
    }
  }

  Future<Directory> _openWithRetries() async {
    for (final delay in _retryDelays) {
      try {
        return await _open();
      } on Exception catch (error) {
        debugPrint('Could not open the storage, trying again: $error');
        await _wait(delay);
      }
    }
    try {
      return await _open();
    } on FileSystemException {
      rethrow;
    } on Exception catch (error) {
      throw IosStorageException('$error');
    }
  }

  Future<Directory> _open() async {
    final support = await _supportDirectory();
    final folder = Directory('${support.path}/georeport');
    // Throws when access is refused: that is not a new installation.
    if (!await folder.exists()) {
      // In this order: if the app stops in between, the next start deletes
      // again.
      await _deleteSignIns();
      await folder.create(recursive: true);
    }
    try {
      await _channel.invokeMethod<void>('excludeFromBackup', folder.path);
    } on Exception catch (error) {
      // The app stays usable, and the next start tries again.
      debugPrint('Could not exclude the files from backups: $error');
    }
    return folder;
  }
}
