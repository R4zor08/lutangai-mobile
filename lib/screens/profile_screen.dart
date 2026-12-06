import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../widgets/profile_drawer.dart';

/// Standalone Player Profile route wrapper preserving the exact Profile & Outfit panel.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: LutangaiColors.ink,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              color: LutangaiColors.bg2,
              child: ProfilePanelContent(
                onClose: () => ref
                    .read(navigationProvider.notifier)
                    .goTo(AppScreen.mainMenu),
                onOpenCharacterSelect: () => ref
                    .read(navigationProvider.notifier)
                    .goTo(AppScreen.characterSelect),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
