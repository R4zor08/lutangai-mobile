import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/enums.dart';
import '../models/settings_model.dart';
import '../providers/app_providers.dart';
import '../services/browser_fullscreen.dart';
import 'arcade_widgets.dart';

/// Settings panel shared by the Main Menu slide-over drawer and standalone Settings screen.
class SettingsPanelContent extends ConsumerStatefulWidget {
  const SettingsPanelContent({
    super.key,
    required this.onClose,
    this.title = 'SETTINGS',
  });

  final VoidCallback onClose;
  final String title;

  @override
  ConsumerState<SettingsPanelContent> createState() =>
      _SettingsPanelContentState();
}

class _SettingsPanelContentState extends ConsumerState<SettingsPanelContent> {
  ControlAction? _listening;
  final FocusNode _keyListenerFocus = FocusNode();

  @override
  void dispose() {
    _keyListenerFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return KeyboardListener(
      focusNode: _keyListenerFocus,
      autofocus: _listening != null,
      onKeyEvent: (event) {
        final target = _listening;
        if (target == null || event is! KeyDownEvent) return;
        if (event.logicalKey != LogicalKeyboardKey.escape) {
          notifier.bindKey(
            target,
            SettingsCatalog.logicalKeyToCode(event.logicalKey),
          );
          ref.read(audioServiceProvider).playSfx('click');
        }
        setState(() => _listening = null);
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.all(isShortLandscape(context) ? 18 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.display,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                    color: LutangaiColors.text,
                  ),
                ),
                IconButton(
                  onPressed: widget.onClose,
                  tooltip: 'Close settings',
                  icon: const Icon(Icons.close, color: LutangaiColors.muted),
                ),
              ],
            ),
            _Section(
              title: 'SOUND',
              children: <Widget>[
                InkWell(
                  onTap: () => notifier.toggleSound(),
                  child: Container(
                    height: 40,
                    color: LutangaiColors.bg,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          s.soundEnabled ? Icons.volume_up : Icons.volume_off,
                          size: 18,
                          color: s.soundEnabled
                              ? LutangaiColors.accent
                              : LutangaiColors.muted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          s.soundEnabled ? 'Sound on' : 'Sound off',
                          style: const TextStyle(
                            fontFamily: LutangaiFonts.sans,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: LutangaiColors.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _SliderRow(
                  label: 'Music',
                  value: s.music,
                  enabled: s.soundEnabled,
                  onChanged: notifier.setMusic,
                ),
                _SliderRow(
                  label: 'Effects',
                  value: s.sfx,
                  enabled: s.soundEnabled,
                  onChanged: notifier.setSfx,
                  onChangeEnd: (_) =>
                      ref.read(audioServiceProvider).playSfx('switch'),
                ),
              ],
            ),
            _Section(
              title: 'GRAPHICS',
              children: <Widget>[
                SegmentedBar<Quality>(
                  value: s.quality,
                  options: const <({Quality value, String label})>[
                    (value: Quality.high, label: 'High'),
                    (value: Quality.medium, label: 'Medium'),
                    (value: Quality.low, label: 'Low'),
                  ],
                  onChanged: notifier.setQuality,
                ),
                const Text(
                  'Low turns off trails and effects. If a race stutters, graphics step down on their own.',
                  style: TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 12,
                    color: LutangaiColors.muted,
                  ),
                ),
                if (BrowserFullscreen.isSupported) ...<Widget>[
                  const SizedBox(height: 8),
                  _SwitchRow(
                    label: 'Browser fullscreen',
                    hint: 'Use the whole browser viewport for racing',
                    value: BrowserFullscreen.isActive,
                    onChanged: (on) {
                      final future = on
                          ? BrowserFullscreen.enter()
                          : BrowserFullscreen.exit();
                      future.whenComplete(() {
                        if (mounted) setState(() {});
                      });
                    },
                  ),
                ],
              ],
            ),
            _Section(
              title: 'CONTROLS',
              children: <Widget>[
                _SwitchRow(
                  label: 'Vibration',
                  hint: 'Buzz on knock-ups and wipeouts, on phones that support it',
                  value: s.haptics,
                  onChanged: notifier.setHaptics,
                ),
                _SwitchRow(
                  label: 'Left-handed',
                  hint: 'Sprint and Skill buttons on the left of the screen',
                  value: s.leftHanded,
                  onChanged: notifier.setLeftHanded,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Keys',
                  style: TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: LutangaiColors.text,
                  ),
                ),
                for (final action in ControlAction.values)
                  _KeyBindRow(
                    action: action,
                    settings: s,
                    listening: _listening == action,
                    onTap: () {
                      setState(() {
                        _listening = _listening == action ? null : action;
                      });
                      _keyListenerFocus.requestFocus();
                    },
                  ),
                if (s.hasCustomKeys)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: notifier.resetKeys,
                      icon: const Icon(Icons.rotate_left, size: 15),
                      label: const Text('Reset keys'),
                    ),
                  ),
              ],
            ),
            _Section(
              title: 'ACCESSIBILITY',
              children: <Widget>[
                _SwitchRow(
                  label: 'Colour assist',
                  hint: 'Pop-up spikes warn with a ! sign and peeking tips, not just a red flash',
                  value: s.colourAssist,
                  onChanged: notifier.setColourAssist,
                ),
                const Text(
                  'Screen shake turns off on its own when your device asks for reduced motion.',
                  style: TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 12,
                    color: LutangaiColors.muted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: isShortLandscape(context) ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(
              fontFamily: LutangaiFonts.display,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              fontStyle: FontStyle.italic,
              color: LutangaiColors.text,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 10),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.onChangeEnd,
  });

  final String label;
  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.4,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 13,
                color: LutangaiColors.text,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: LutangaiColors.accent,
                inactiveTrackColor: LutangaiColors.surface,
                thumbColor: LutangaiColors.accent,
                overlayColor: LutangaiColors.accent.withValues(alpha: 0.2),
                trackHeight: 4,
              ),
              child: Slider(
                value: value,
                min: 0,
                max: 1,
                divisions: 20,
                onChanged: enabled ? onChanged : null,
                onChangeEnd: enabled ? onChangeEnd : null,
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '${(value * 100).round()}%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontFamily: LutangaiFonts.mono,
                fontSize: 12,
                color: LutangaiColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: LutangaiColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 12,
                    color: LutangaiColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AnimatedContainer(
            duration: LutangaiMotion.fast,
            width: 44,
            height: 24,
            color: value ? LutangaiColors.accent : LutangaiColors.surface,
            padding: const EdgeInsets.all(4),
            child: AnimatedAlign(
              duration: LutangaiMotion.fast,
              curve: LutangaiMotion.ease,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 16,
                height: 16,
                color: LutangaiColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyBindRow extends StatelessWidget {
  const _KeyBindRow({
    required this.action,
    required this.settings,
    required this.listening,
    required this.onTap,
  });

  final ControlAction action;
  final GameSettings settings;
  final bool listening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shown = settings.effectiveCode(action);
    final boundElsewhere = settings.keys.values.whereType<String>().toSet();
    final also = SettingsCatalog.builtIn[action]!
        .where(
          (k) =>
              !boundElsewhere.contains(k) &&
              SettingsCatalog.keyName(k) != SettingsCatalog.keyName(shown),
        )
        .map(SettingsCatalog.keyName)
        .toSet()
        .take(3)
        .toList();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: LutangaiColors.surface)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  action.label,
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 13,
                    color: LutangaiColors.text,
                  ),
                ),
                if (also.isNotEmpty)
                  Text(
                    'Also ${also.join(', ')}',
                    style: const TextStyle(
                      fontFamily: LutangaiFonts.sans,
                      fontSize: 11,
                      color: LutangaiColors.muted,
                    ),
                  ),
              ],
            ),
          ),
          InkWell(
            onTap: onTap,
            child: Container(
              height: 36,
              constraints: const BoxConstraints(minWidth: 96),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              color: listening ? LutangaiColors.accent : LutangaiColors.bg,
              alignment: Alignment.center,
              child: Text(
                listening ? 'Press a key' : SettingsCatalog.keyName(shown),
                style: TextStyle(
                  fontFamily: LutangaiFonts.mono,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: listening ? LutangaiColors.ink : LutangaiColors.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
