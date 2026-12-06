import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../widgets/settings_drawer.dart';

/// Standalone Settings route wrapper matching the Settings slide-over drawer.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: LutangaiColors.ink,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              color: LutangaiColors.bg2,
              child: SettingsPanelContent(
                onClose: () => ref
                    .read(navigationProvider.notifier)
                    .goTo(AppScreen.mainMenu),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
