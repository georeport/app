import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/api/https_only_sockets.dart';
import 'src/api/transport.dart';
import 'src/app.dart';
import 'src/errors/retry_load.dart';
import 'src/language/app_language.dart';

Future<void> main() async {
  // A browser has no sockets of its own and blocks http from https pages.
  if (!httpAllowed && !kIsWeb) {
    HttpOverrides.global = HttpsOnlySockets();
  }
  // The bundled IBM Plex fonts are not a pub package, so their OFL license
  // must be registered by hand to appear on the licenses page.
  LicenseRegistry.addLicense(() async* {
    final ofl = await rootBundle.loadString('fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const [
      'IBM Plex Sans',
      'IBM Plex Sans JP',
    ], ofl);
  });
  WidgetsFlutterBinding.ensureInitialized();
  final language = await AppLanguageStore().read();
  runApp(
    ProviderScope(
      retry: retryLoad,
      overrides: [initialAppLanguageProvider.overrideWithValue(language)],
      child: const GeoreportApp(),
    ),
  );
}
