import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app.dart';
import 'providers/app_providers.dart';
import 'services/storage_service.dart';
import 'services/system_ui_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Landscape lock + fullscreen immersive mode on phones / tablets. The
  // immersive mode is re-applied on every resume by `AppLifecycleScope`.
  await SystemUi.applyGameplayChrome();
  final storage = await StorageService.create();
  runApp(
    ProviderScope(
      overrides: [storageServiceProvider.overrideWithValue(storage)],
      child: const LutangaiApp(),
    ),
  );
}
