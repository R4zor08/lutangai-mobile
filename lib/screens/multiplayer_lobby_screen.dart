import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../core/back_navigation.dart';
import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/profile_model.dart';
import '../models/race_ui_models.dart';
import '../networking/lan_network_info.dart';
import '../networking/native_lan_host.dart';
import '../networking/network_defaults.dart';
import '../networking/room_controller.dart';
import '../providers/app_providers.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/map_thumb.dart';
import '../widgets/runner_sprite.dart';

/// Live Phase 5B.6 Multiplayer UI supporting:
/// - Native IPv4 LAN hosting on Android & Windows (default port 8080 + alt port)
/// - Wi-Fi & mobile hotspot manual IP:port entry + optional UDP room discovery
/// - Secure WebSocket (`wss://`) Online multiplayer via compatible Node.js `/ws`
/// - 2–8 player lobby with nicknames, character select, ready state, and AI bots
class MultiplayerLobbyScreen extends ConsumerStatefulWidget {
  const MultiplayerLobbyScreen({super.key, this.initialView});

  final LobbyView? initialView;

  @override
  ConsumerState<MultiplayerLobbyScreen> createState() =>
      _MultiplayerLobbyScreenState();
}

class _MultiplayerLobbyScreenState
    extends ConsumerState<MultiplayerLobbyScreen> {
  bool _serverSettingsOpen = false;
  bool _copied = false;
  bool _explicitNavigation = false;

  late final TextEditingController _joinCodeController;
  late final TextEditingController _lanIpController;
  late final TextEditingController _lanPortController;
  late final TextEditingController _nicknameController;

  late final BackHandlerRegistry _backRegistry;

  /// Android back button / system back gesture: close the server drawer
  /// first, otherwise behave exactly like the on-screen back button.
  bool _onSystemBack() {
    if (!mounted) return false;
    if (_serverSettingsOpen) {
      setState(() => _serverSettingsOpen = false);
      return true;
    }
    unawaited(_goBack());
    return true;
  }

  Future<void> _goBack() async {
    final lobby = ref.read(lobbyProvider);
    final lobbyNotifier = ref.read(lobbyProvider.notifier);
    final view = _activeView(lobby);
    ref.read(audioServiceProvider).playSfx('click');
    if (view == LobbyView.menu && lobby.roomStatus == RoomStatus.idle) {
      await lobbyNotifier.stopDiscoveryScan();
      if (!mounted) return;
      ref.read(navigationProvider.notifier).goTo(AppScreen.mainMenu);
    } else {
      _explicitNavigation = true;
      await lobbyNotifier.returnToMenu();
    }
  }

  @override
  void initState() {
    super.initState();
    _backRegistry = ref.read(backHandlerRegistryProvider)
      ..register(_onSystemBack);
    final lobby = ref.read(lobbyProvider);
    final profile = ref.read(profileProvider);
    _joinCodeController = TextEditingController(text: lobby.joinCode);
    _lanIpController = TextEditingController(text: lobby.lanIp);
    _lanPortController = TextEditingController(text: '${lobby.lanPort}');
    _nicknameController = TextEditingController(text: profile.nickname);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(lobbyProvider.notifier);
      final cur = ref.read(lobbyProvider);
      if (cur.roomStatus == RoomStatus.idle &&
          widget.initialView != null &&
          widget.initialView != cur.view) {
        notifier.setView(widget.initialView!);
      }
      unawaited(notifier.refreshLocalAddresses());
      final activeView = cur.roomStatus == RoomStatus.idle
          ? (widget.initialView ?? cur.view)
          : cur.view;
      if (activeView == LobbyView.join &&
          cur.connectionMode == ConnectionMode.lan) {
        unawaited(notifier.startDiscoveryScan());
      }
    });
  }

  @override
  void didUpdateWidget(covariant MultiplayerLobbyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialView != null &&
        widget.initialView != oldWidget.initialView) {
      _explicitNavigation = false;
      final cur = ref.read(lobbyProvider);
      if (cur.roomStatus == RoomStatus.idle) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref.read(lobbyProvider.notifier).setView(widget.initialView!);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _backRegistry.unregister(_onSystemBack);
    _joinCodeController.dispose();
    _lanIpController.dispose();
    _lanPortController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  LobbyView _activeView(LobbyUiState lobby) {
    if (lobby.roomStatus != RoomStatus.idle || _explicitNavigation) {
      return lobby.view;
    }
    return widget.initialView ?? lobby.view;
  }

  void _navigateView(LobbyView next) {
    _explicitNavigation = true;
    final notifier = ref.read(lobbyProvider.notifier);
    notifier.setView(next);
    final mode = ref.read(lobbyProvider).connectionMode;
    if (next == LobbyView.join && mode == ConnectionMode.lan) {
      unawaited(notifier.startDiscoveryScan());
    } else {
      unawaited(notifier.stopDiscoveryScan());
    }
    if (next == LobbyView.host || next == LobbyView.menu) {
      unawaited(notifier.refreshLocalAddresses());
    }
  }

  @override
  Widget build(BuildContext context) {
    final lobby = ref.watch(lobbyProvider);
    final profile = ref.watch(profileProvider);
    final lobbyNotifier = ref.read(lobbyProvider.notifier);
    final short = isShortLandscape(context);
    final view = _activeView(lobby);

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      backgroundColor: LutangaiColors.ink,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            short ? 16 : 28,
            short ? 8 : 18,
            short ? 16 : 28,
            (short ? 8 : 18) + bottomInset,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Header
              Row(
                children: <Widget>[
                  TextButton.icon(
                    onPressed: () => unawaited(_goBack()),
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: Text(
                      (view == LobbyView.menu &&
                              lobby.roomStatus == RoomStatus.idle)
                          ? 'Menu'
                          : (view == LobbyView.lobbyHost ||
                                view == LobbyView.lobbyGuest)
                          ? 'Leave room'
                          : 'Multiplayer',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _headerTitle(view),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: LutangaiFonts.display,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        fontStyle: FontStyle.italic,
                        color: LutangaiColors.text,
                      ),
                    ),
                  ),
                  if (view == LobbyView.menu ||
                      view == LobbyView.host ||
                      view == LobbyView.join)
                    TextButton.icon(
                      onPressed: () => setState(
                        () => _serverSettingsOpen = !_serverSettingsOpen,
                      ),
                      icon: const Icon(Icons.dns_outlined, size: 16),
                      label: Text(
                        _serverSettingsOpen
                            ? 'Hide servers'
                            : 'Server settings',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _serverSettingsOpen
                    ? _ServerSettingsCard(
                        config: lobby.serverConfig,
                        health: lobby.health,
                        checking: lobby.checkingHealth,
                        onSave: (cfg) => lobbyNotifier.saveServerConfig(cfg),
                        onCheck: (cfg) => lobbyNotifier.checkServerHealth(cfg),
                        onReset: lobbyNotifier.resetServers,
                        onClose: () =>
                            setState(() => _serverSettingsOpen = false),
                      )
                    : _buildViewBody(
                        context,
                        view,
                        lobby,
                        profile,
                        lobbyNotifier,
                        short,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _headerTitle(LobbyView v) {
    switch (v) {
      case LobbyView.menu:
        return 'MULTIPLAYER';
      case LobbyView.host:
        return 'HOST GAME';
      case LobbyView.join:
        return 'JOIN GAME';
      case LobbyView.connecting:
        return 'CONNECTING';
      case LobbyView.lobbyHost:
      case LobbyView.lobbyGuest:
        return 'MULTIPLAYER LOBBY';
      case LobbyView.error:
        return 'CONNECTION ERROR';
    }
  }

  Widget _buildViewBody(
    BuildContext context,
    LobbyView view,
    LobbyUiState lobby,
    PlayerProfile profile,
    LobbyNotifier lobbyNotifier,
    bool short,
  ) {
    switch (view) {
      case LobbyView.menu:
        return _buildMenu(lobby, profile, lobbyNotifier, short);
      case LobbyView.host:
        return _buildHost(lobby, lobbyNotifier, short);
      case LobbyView.join:
        return _buildJoin(lobby, lobbyNotifier, short);
      case LobbyView.connecting:
        return _buildConnecting(lobby, lobbyNotifier);
      case LobbyView.error:
        return _buildError(lobby, lobbyNotifier);
      case LobbyView.lobbyHost:
      case LobbyView.lobbyGuest:
        return _buildLobby(lobby, profile, lobbyNotifier, short);
    }
  }

  Widget _buildMenu(
    LobbyUiState lobby,
    PlayerProfile profile,
    LobbyNotifier lobbyNotifier,
    bool short,
  ) {
    final runner = CharacterCatalog.byId(profile.charId);
    final isLan = lobby.connectionMode == ConnectionMode.lan;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SegmentedBar<ConnectionMode>(
                value: lobby.connectionMode,
                options: const <({ConnectionMode value, String label})>[
                  (
                    value: ConnectionMode.lan,
                    label: 'LAN · Wi-Fi / Hotspot IP',
                  ),
                  (value: ConnectionMode.internet, label: 'Online · WSS'),
                ],
                onChanged: lobbyNotifier.setConnectionMode,
              ),
              const SizedBox(height: 8),
              Text(
                lobby.connectionMode.description,
                style: const TextStyle(
                  fontFamily: LutangaiFonts.sans,
                  fontSize: 13,
                  color: LutangaiColors.muted,
                ),
              ),
              const SizedBox(height: 12),
              if (isLan) ...<Widget>[
                _ReachableAddressesPanel(
                  addresses: lobby.localAddresses,
                  port: lobby.lanPort,
                  scanning: lobby.scanningAddresses,
                  selectedIp: lobby.lanIp,
                  onRefresh: () =>
                      unawaited(lobbyNotifier.refreshLocalAddresses()),
                  onSelect: (ip) {
                    lobbyNotifier.setLanIp(ip);
                    _lanIpController.text = ip;
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _lanIpController,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          color: LutangaiColors.text,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Host LAN IP (e.g. 192.168.43.1)',
                          labelStyle: TextStyle(color: LutangaiColors.muted),
                          filled: true,
                          fillColor: LutangaiColors.bg2,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        onChanged: lobbyNotifier.setLanIp,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 100,
                      child: TextField(
                        controller: _lanPortController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          color: LutangaiColors.text,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Port',
                          labelStyle: TextStyle(color: LutangaiColors.muted),
                          filled: true,
                          fillColor: LutangaiColors.bg2,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        onChanged: (v) {
                          final parsed = int.tryParse(v.trim());
                          if (parsed != null &&
                              NetworkDefaults.isValidPort(parsed)) {
                            lobbyNotifier.setLanPort(parsed);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    ArcadeButton(
                      label: 'Save IP',
                      size: ArcadeButtonSize.sm,
                      variant: ArcadeButtonVariant.secondary,
                      onPressed: lobbyNotifier.saveLanEndpoint,
                    ),
                  ],
                ),
              ] else ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(12),
                  color: LutangaiColors.bg2,
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.lock_outline,
                        color: LutangaiColors.accent,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          lobby.serverConfig.signal.isEmpty
                              ? 'Set an Online HTTPS/WSS server under Server Settings to host or join over the internet.'
                              : () {
                                  final u = NetworkDefaults.serverWsUrl(
                                    lobby.serverConfig.signal,
                                    requireTls: true,
                                  );
                                  return 'Online Server: ${u.isEmpty ? "Requires HTTPS / WSS URL" : u}';
                                }(),
                          style: const TextStyle(
                            fontFamily: LutangaiFonts.mono,
                            fontSize: 12,
                            color: LutangaiColors.text,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _serverSettingsOpen = true),
                        child: const Text('Configure'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _ChoiceCard(
                      title: 'Host Game',
                      subtitle: isLan
                          ? 'Start a local WebSocket room on port ${lobby.lanPort}. No internet required.'
                          : 'Open a 5-character room on your WSS server.',
                      icon: Icons.hub,
                      onTap: () {
                        ref.read(audioServiceProvider).playSfx('click');
                        _navigateView(LobbyView.host);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ChoiceCard(
                      title: 'Join Game',
                      subtitle: isLan
                          ? 'Scan nearby LAN rooms or enter Host IP, Port & Room Code.'
                          : 'Enter a 5-character online room code.',
                      icon: Icons.login,
                      onTap: () {
                        ref.read(audioServiceProvider).playSfx('click');
                        _navigateView(LobbyView.join);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                color: LutangaiColors.bg2,
                child: Row(
                  children: <Widget>[
                    RunnerSprite(
                      charId: runner.id,
                      outfitId: profile.wornOutfitFor(runner.id).id,
                      pose: RunnerPose.ready,
                      scale: 1.8,
                      animate: false,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Racing as ${profile.nickname} (${runner.name})',
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: LutangaiColors.text,
                            ),
                          ),
                          Text(
                            isLan
                                ? 'Supports 2–8 racers over Wi-Fi or mobile hotspot.'
                                : 'Reuses Node.js /ws backend over secure WSS (no PeerJS).',
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontSize: 12,
                              color: LutangaiColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHost(
    LobbyUiState lobby,
    LobbyNotifier lobbyNotifier,
    bool short,
  ) {
    final s = lobby.settings;
    final isLan = lobby.connectionMode == ConnectionMode.lan;
    final canNativeHost = NativeLanHostServer.isSupported;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'ROOM CONFIGURATION',
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                  color: LutangaiColors.accent,
                ),
              ),
              const SizedBox(height: 8),
              if (isLan) ...<Widget>[
                _ReachableAddressesPanel(
                  addresses: lobby.localAddresses,
                  port: lobby.lanPort,
                  scanning: lobby.scanningAddresses,
                  selectedIp: lobby.lanIp,
                  onRefresh: () =>
                      unawaited(lobbyNotifier.refreshLocalAddresses()),
                  onSelect: (ip) {
                    lobbyNotifier.setLanIp(ip);
                    _lanIpController.text = ip;
                  },
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  color: LutangaiColors.bg2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SizedBox(
                            width: 130,
                            child: TextField(
                              controller: _lanPortController,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                color: LutangaiColors.text,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Server Port',
                                helperText: 'Default 8080',
                                helperStyle: TextStyle(
                                  fontFamily: LutangaiFonts.mono,
                                  fontSize: 10,
                                  color: LutangaiColors.muted,
                                ),
                                filled: true,
                                fillColor: LutangaiColors.bg,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onChanged: (v) {
                                final parsed = int.tryParse(v.trim());
                                if (parsed != null &&
                                    NetworkDefaults.isValidPort(parsed)) {
                                  lobbyNotifier.setLanPort(parsed);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 6,
                              children: <Widget>[
                                FilterChip(
                                  label: const Text('Alt port if busy'),
                                  selected: lobby.allowAlternativePort,
                                  selectedColor: LutangaiColors.accent,
                                  labelStyle: TextStyle(
                                    color: lobby.allowAlternativePort
                                        ? LutangaiColors.ink
                                        : LutangaiColors.text,
                                    fontSize: 12,
                                  ),
                                  onSelected:
                                      lobbyNotifier.setAllowAlternativePort,
                                ),
                                FilterChip(
                                  label: const Text('UDP room discovery'),
                                  selected: lobby.enableUdpDiscovery,
                                  selectedColor: LutangaiColors.accent,
                                  labelStyle: TextStyle(
                                    color: lobby.enableUdpDiscovery
                                        ? LutangaiColors.ink
                                        : LutangaiColors.text,
                                    fontSize: 12,
                                  ),
                                  onSelected:
                                      lobbyNotifier.setEnableUdpDiscovery,
                                ),
                                if (canNativeHost)
                                  FilterChip(
                                    label: const Text('Use external relay'),
                                    selected: lobby.useExternalRelay,
                                    selectedColor: LutangaiColors.accent,
                                    labelStyle: TextStyle(
                                      color: lobby.useExternalRelay
                                          ? LutangaiColors.ink
                                          : LutangaiColors.text,
                                      fontSize: 12,
                                    ),
                                    onSelected:
                                        lobbyNotifier.setUseExternalRelay,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (!canNativeHost)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text(
                            'Browser builds cannot bind a local TCP server directly; host natively on Android/Windows or enter an external LAN Node.js relay under Server Settings.',
                            style: TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontSize: 11,
                              color: LutangaiColors.accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _HostField(
                label: 'Mode',
                child: SegmentedBar<GameMode>(
                  value: s.mode,
                  options: const <({GameMode value, String label})>[
                    (value: GameMode.solo, label: 'Race'),
                    (value: GameMode.endless, label: 'Endless'),
                  ],
                  onChanged: (m) =>
                      lobbyNotifier.updateRoomSettings(s.copyWith(mode: m)),
                ),
              ),
              if (s.mode != GameMode.endless)
                _HostField(
                  label: 'Map',
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final m in MapCatalog.raceMaps)
                        ChoiceChip(
                          label: Text(m.name),
                          selected: s.mapId == m.id,
                          selectedColor: LutangaiColors.accent,
                          labelStyle: TextStyle(
                            color: s.mapId == m.id
                                ? LutangaiColors.ink
                                : LutangaiColors.text,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) => lobbyNotifier.updateRoomSettings(
                            s.copyWith(mapId: m.id),
                          ),
                        ),
                    ],
                  ),
                ),
              _HostField(
                label: 'Track & AI Bots (2–8 Total Racers)',
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: SegmentedBar<TrackLevel>(
                        value: s.track,
                        options: const <({TrackLevel value, String label})>[
                          (value: TrackLevel.easy, label: 'Easy'),
                          (value: TrackLevel.normal, label: 'Normal'),
                          (value: TrackLevel.hard, label: 'Hard'),
                          (value: TrackLevel.insane, label: 'Insane'),
                        ],
                        onChanged: (t) => lobbyNotifier.updateRoomSettings(
                          s.copyWith(track: t),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    StepCounter(
                      value: s.bots,
                      min: 0,
                      max: 6,
                      onChanged: (b) =>
                          lobbyNotifier.updateRoomSettings(s.copyWith(bots: b)),
                    ),
                  ],
                ),
              ),
              _HostField(
                label: 'Length & Style',
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    if (s.mode != GameMode.endless)
                      SizedBox(
                        width: 260,
                        child: SegmentedBar<RaceLength>(
                          value: s.length,
                          options: const <({RaceLength value, String label})>[
                            (value: RaceLength.short, label: 'Short'),
                            (value: RaceLength.standard, label: 'Standard'),
                            (value: RaceLength.long, label: 'Long'),
                          ],
                          onChanged: (l) => lobbyNotifier.updateRoomSettings(
                            s.copyWith(length: l),
                          ),
                        ),
                      ),
                    SizedBox(
                      width: 220,
                      child: SegmentedBar<RaceStyle>(
                        value: s.style,
                        options: const <({RaceStyle value, String label})>[
                          (value: RaceStyle.arcade, label: 'Arcade'),
                          (value: RaceStyle.gravity, label: 'Classic'),
                        ],
                        onChanged: (st) => lobbyNotifier.updateRoomSettings(
                          s.copyWith(style: st),
                        ),
                      ),
                    ),
                    if (s.style == RaceStyle.arcade)
                      SizedBox(
                        width: 220,
                        child: SegmentedBar<bool>(
                          value: s.skills,
                          options: const <({bool value, String label})>[
                            (value: true, label: 'Orbs on'),
                            (value: false, label: 'Clean racing'),
                          ],
                          onChanged: (sk) => lobbyNotifier.updateRoomSettings(
                            s.copyWith(skills: sk),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (s.bots > 0)
                _HostField(
                  label: 'AI Skill',
                  child: SegmentedBar<Difficulty>(
                    value: s.difficulty,
                    options: const <({Difficulty value, String label})>[
                      (value: Difficulty.easy, label: 'Easy'),
                      (value: Difficulty.normal, label: 'Normal'),
                      (value: Difficulty.hard, label: 'Hard'),
                      (value: Difficulty.expert, label: 'Expert'),
                    ],
                    onChanged: (d) => lobbyNotifier.updateRoomSettings(
                      s.copyWith(difficulty: d),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              ArcadeButton(
                label: isLan
                    ? 'Open LAN Room (Port ${lobby.lanPort})'
                    : 'Open Online Room',
                onPressed: () {
                  ref.read(audioServiceProvider).playSfx('click');
                  _explicitNavigation = true;
                  unawaited(lobbyNotifier.createRoom());
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJoin(
    LobbyUiState lobby,
    LobbyNotifier lobbyNotifier,
    bool short,
  ) {
    final isLan = lobby.connectionMode == ConnectionMode.lan;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (isLan) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(12),
                  color: LutangaiColors.bg2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Expanded(
                            child: Text(
                              'NEARBY LAN ROOMS (OPTIONAL UDP DISCOVERY)',
                              style: TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: LutangaiColors.accent,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                unawaited(lobbyNotifier.probeDiscoveryNow()),
                            icon: const Icon(Icons.radar, size: 15),
                            label: Text(
                              lobby.scanningDiscovery ? 'Scan' : 'Start scan',
                            ),
                          ),
                        ],
                      ),
                      if (lobby.discoveredRooms.isEmpty)
                        const Text(
                          'No LAN broadcasts seen yet. Some mobile hotspots block UDP broadcasts — manual Host IP & Port entry below always works.',
                          style: TextStyle(
                            fontFamily: LutangaiFonts.sans,
                            fontSize: 11,
                            color: LutangaiColors.muted,
                          ),
                        )
                      else
                        for (final r in lobby.discoveredRooms)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.wifi_tethering,
                              color: LutangaiColors.success,
                            ),
                            title: Text(
                              '${r.roomCode} · ${r.hostName}',
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontWeight: FontWeight.w700,
                                color: LutangaiColors.text,
                              ),
                            ),
                            subtitle: Text(
                              '${r.hostAddress}:${r.wsPort} · ${r.playerCount}/${r.maxPlayers} racers${r.racing ? " · In race" : ""}',
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontSize: 11,
                                color: LutangaiColors.muted,
                              ),
                            ),
                            trailing: ArcadeButton(
                              label: 'Select',
                              size: ArcadeButtonSize.sm,
                              variant: ArcadeButtonVariant.secondary,
                              onPressed: () {
                                lobbyNotifier.selectDiscoveredRoom(r);
                                _lanIpController.text = r.hostAddress;
                                _lanPortController.text = '${r.wsPort}';
                                _joinCodeController.text = r.roomCode;
                              },
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _lanIpController,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          color: LutangaiColors.text,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Manual Host IP Address',
                          hintText: '192.168.43.1',
                          filled: true,
                          fillColor: LutangaiColors.bg2,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        onChanged: lobbyNotifier.setLanIp,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: _lanPortController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          color: LutangaiColors.text,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Port',
                          hintText: '8080',
                          filled: true,
                          fillColor: LutangaiColors.bg2,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        onChanged: (v) {
                          final parsed = int.tryParse(v.trim());
                          if (parsed != null &&
                              NetworkDefaults.isValidPort(parsed)) {
                            lobbyNotifier.setLanPort(parsed);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              const Text(
                'ENTER 5-CHARACTER ROOM CODE',
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: LutangaiColors.text,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _joinCodeController,
                textAlign: TextAlign.center,
                maxLength: 5,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  fontFamily: LutangaiFonts.mono,
                  fontSize: 32,
                  letterSpacing: 6,
                  fontWeight: FontWeight.w700,
                  color: LutangaiColors.accent,
                ),
                decoration: const InputDecoration(
                  hintText: 'K7QF2',
                  hintStyle: TextStyle(color: LutangaiColors.muted),
                  counterText: '',
                  filled: true,
                  fillColor: LutangaiColors.bg2,
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(
                      color: LutangaiColors.accent,
                      width: 2,
                    ),
                  ),
                ),
                onChanged: lobbyNotifier.setJoinCode,
              ),
              const SizedBox(height: 14),
              ArcadeButton(
                label: isLan ? 'Join LAN Room' : 'Join Online Room',
                onPressed: () {
                  ref.read(audioServiceProvider).playSfx('click');
                  _explicitNavigation = true;
                  final parsedPort = int.tryParse(
                    _lanPortController.text.trim(),
                  );
                  unawaited(
                    lobbyNotifier.joinRoom(
                      overrideCode: _joinCodeController.text,
                      overrideHostAddress: isLan ? _lanIpController.text : null,
                      overridePort: parsedPort,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConnecting(LobbyUiState lobby, LobbyNotifier lobbyNotifier) {
    final target =
        lobby.wsEndpoint ??
        (lobby.isHost
            ? 'Binding LAN WebSocket server on port ${lobby.lanPort}…'
            : 'Connecting to ${lobby.roomCode}…');
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const CircularProgressIndicator(color: LutangaiColors.accent),
          const SizedBox(height: 16),
          Text(
            lobby.isHost ? 'OPENING ROOM…' : 'CONNECTING TO ROOM…',
            style: const TextStyle(
              fontFamily: LutangaiFonts.display,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              fontStyle: FontStyle.italic,
              color: LutangaiColors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            target,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: LutangaiFonts.mono,
              fontSize: 12,
              color: LutangaiColors.muted,
            ),
          ),
          const SizedBox(height: 16),
          ArcadeButton(
            label: 'Cancel',
            variant: ArcadeButtonVariant.secondary,
            size: ArcadeButtonSize.sm,
            onPressed: () {
              _explicitNavigation = true;
              unawaited(lobbyNotifier.returnToMenu());
            },
          ),
        ],
      ),
    );
  }

  Widget _buildError(LobbyUiState lobby, LobbyNotifier lobbyNotifier) {
    final msg = lobby.errorMessage.isNotEmpty
        ? lobby.errorMessage
        : 'Could not reach the multiplayer room.';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: LutangaiColors.bg2,
            border: Border(
              left: BorderSide(color: LutangaiColors.danger, width: 4),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.error_outline,
                    color: LutangaiColors.danger,
                    size: 28,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      lobby.closedReason != null
                          ? 'ROOM CLOSED'
                          : 'CANNOT REACH ROOM',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: LutangaiFonts.display,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        fontStyle: FontStyle.italic,
                        color: LutangaiColors.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                msg,
                style: const TextStyle(
                  fontFamily: LutangaiFonts.sans,
                  fontSize: 14,
                  color: LutangaiColors.muted,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  ArcadeButton(
                    label: 'Try Again',
                    size: ArcadeButtonSize.sm,
                    onPressed: () {
                      _explicitNavigation = true;
                      lobbyNotifier.clearErrorToJoin();
                    },
                  ),
                  ArcadeButton(
                    label: 'Back to Multiplayer',
                    variant: ArcadeButtonVariant.secondary,
                    size: ArcadeButtonSize.sm,
                    onPressed: () {
                      _explicitNavigation = true;
                      unawaited(lobbyNotifier.returnToMenu());
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLobby(
    LobbyUiState lobby,
    PlayerProfile profile,
    LobbyNotifier lobbyNotifier,
    bool short,
  ) {
    final s = lobby.settings;
    final map = MapCatalog.byId(
      s.mode == GameMode.endless ? 'endless-run' : s.mapId,
    );
    final totalUsed = (lobby.members.length + s.bots).clamp(0, maxRunners);
    final openSlots = (maxRunners - totalUsed).clamp(0, maxRunners);
    final unreadyCount = lobby.members
        .where((m) => !m.isHost && !m.ready)
        .length;
    final hostStartHint = lobby.members.length < 2
        ? 'Need at least 2 human racers (1 friend to join with code ${lobby.roomCode}).'
        : unreadyCount > 0
        ? 'Waiting for $unreadyCount runner(s) to ready up.'
        : 'Everyone is ready. All devices count down together.';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Left: Room code + Reachable IP + 2–8 Racer Roster
        Expanded(
          flex: 6,
          child: Container(
            color: LutangaiColors.bg2,
            padding: EdgeInsets.all(short ? 12 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'ROOM CODE',
                          style: TextStyle(
                            fontFamily: LutangaiFonts.mono,
                            fontSize: 11,
                            color: LutangaiColors.muted,
                          ),
                        ),
                        Text(
                          lobby.roomCode.isEmpty ? '-----' : lobby.roomCode,
                          style: TextStyle(
                            fontFamily: LutangaiFonts.mono,
                            fontSize: short ? 24 : 32,
                            letterSpacing: short ? 3 : 4,
                            fontWeight: FontWeight.w700,
                            color: LutangaiColors.accent,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(width: short ? 6 : 12),
                    IconButton(
                      onPressed: lobby.roomCode.isEmpty
                          ? null
                          : () {
                              Clipboard.setData(
                                ClipboardData(text: lobby.roomCode),
                              );
                              setState(() => _copied = true);
                            },
                      tooltip: 'Copy room code',
                      icon: Icon(
                        _copied ? Icons.check : Icons.copy,
                        color: _copied
                            ? LutangaiColors.success
                            : LutangaiColors.text,
                      ),
                    ),
                    if (lobby.roomCode.isNotEmpty)
                      IconButton(
                        onPressed: () {
                          final joinAddress = lobby.primaryJoinAddress ??
                              (lobby.lanIp.isNotEmpty
                                  ? '${lobby.lanIp}:${lobby.lanPort}'
                                  : null);
                          final invite = lobby.connectionMode ==
                                  ConnectionMode.internet
                              ? NetworkDefaults.serverWsUrl(
                                  lobby.serverConfig.signal,
                                  requireTls: true,
                                )
                              : (joinAddress != null
                                  ? 'ws://$joinAddress/ws'
                                  : '');
                          final payload = invite.isEmpty
                              ? 'Room ${lobby.roomCode}'
                              : 'Room ${lobby.roomCode} · $invite';
                          Clipboard.setData(ClipboardData(text: payload));
                          setState(() => _copied = true);
                        },
                        tooltip: 'Copy invite',
                        icon: const Icon(
                          Icons.link,
                          color: LutangaiColors.muted,
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Text(
                            '$totalUsed / $maxRunners racers (${lobby.members.length} human · ${s.bots} AI)',
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.mono,
                              fontSize: 12,
                              color: LutangaiColors.muted,
                            ),
                          ),
                          if (lobby.reconnecting)
                            const Text(
                              'RECONNECTING…',
                              style: TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: LutangaiColors.danger,
                              ),
                            )
                          else if (lobby.ping != null)
                            Text(
                              '${lobby.ping} ms · ${(lobby.quality ?? ConnectionQuality.good).name.toUpperCase()}',
                              style: TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: lobby.quality == ConnectionQuality.poor
                                    ? LutangaiColors.danger
                                    : lobby.quality == ConnectionQuality.fair
                                    ? LutangaiColors.accent
                                    : LutangaiColors.success,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (lobby.isHost &&
                    lobby.connectionMode == ConnectionMode.lan) ...<Widget>[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    color: LutangaiColors.bg,
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.lan_outlined,
                          size: 16,
                          color: LutangaiColors.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lobby.localAddresses.isNotEmpty
                                ? 'Join IP: ${lobby.localAddresses.map((a) => "${a.address}:${lobby.boundPort ?? lobby.lanPort}").join("  |  ")}'
                                      '${lobby.usedAlternativePort ? " (alt port)" : ""}'
                                : 'LAN Server Port ${lobby.boundPort ?? lobby.lanPort}${lobby.usedAlternativePort ? " (alt port)" : ""} — check Wi-Fi/hotspot IP',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.mono,
                              fontSize: 11,
                              color: LutangaiColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: <Widget>[
                      for (final m in lobby.members) ...<Widget>[
                        _LobbyMemberTile(member: m),
                        const Divider(height: 1, color: LutangaiColors.surface),
                      ],
                      for (var bi = 0; bi < s.bots; bi++) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: <Widget>[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.smart_toy_outlined,
                                color: LutangaiColors.muted,
                                size: 22,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'AI Bot ${bi + 1}',
                                  style: const TextStyle(
                                    fontFamily: LutangaiFonts.sans,
                                    fontWeight: FontWeight.w600,
                                    color: LutangaiColors.muted,
                                  ),
                                ),
                              ),
                              Text(
                                s.difficulty.label.toUpperCase(),
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.mono,
                                  fontSize: 11,
                                  color: LutangaiColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: LutangaiColors.surface),
                      ],
                      if (openSlots > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            lobby.members.length < 2
                                ? 'Waiting for players to join with code ${lobby.roomCode}… ($openSlots slots free)'
                                : '$openSlots open slot(s) remaining (up to 8 racers).',
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontSize: 12,
                              color: LutangaiColors.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 14),

        // Right: Settings + Profile/Runner Picker + Start / Ready Actions
        Expanded(
          flex: 5,
          child: Container(
            color: LutangaiColors.bg2,
            padding: EdgeInsets.all(short ? 12 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SizedBox(
                          height: short ? 74 : 104,
                          child: MapThumb(mapId: map.id),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          map.name,
                          style: const TextStyle(
                            fontFamily: LutangaiFonts.display,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                            color: LutangaiColors.text,
                          ),
                        ),
                        Text(
                          '${s.mode == GameMode.endless ? 'Endless' : s.length.label} · ${s.track.label} track · '
                          '${s.style == RaceStyle.arcade ? (s.skills ? 'Orbs on' : 'Clean racing') : 'Classic'} · '
                          '${s.bots > 0 ? '${s.bots} AI (${s.difficulty.label})' : 'No AI'}',
                          style: const TextStyle(
                            fontFamily: LutangaiFonts.sans,
                            fontSize: 12,
                            color: LutangaiColors.muted,
                          ),
                        ),
                        if (lobby.isHost && !lobby.racing) ...<Widget>[
                          const SizedBox(height: 8),
                          SegmentedBar<GameMode>(
                            compact: true,
                            value: s.mode,
                            options: const <({GameMode value, String label})>[
                              (value: GameMode.solo, label: 'Race'),
                              (value: GameMode.endless, label: 'Endless'),
                            ],
                            onChanged: (m) => lobbyNotifier.updateRoomSettings(
                              s.copyWith(mode: m),
                            ),
                          ),
                          if (s.mode != GameMode.endless) ...<Widget>[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: <Widget>[
                                for (final m in MapCatalog.raceMaps)
                                  ChoiceChip(
                                    label: Text(
                                      m.name,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    selected: s.mapId == m.id,
                                    selectedColor: LutangaiColors.accent,
                                    labelStyle: TextStyle(
                                      color: s.mapId == m.id
                                          ? LutangaiColors.ink
                                          : LutangaiColors.text,
                                    ),
                                    onSelected: (_) =>
                                        lobbyNotifier.updateRoomSettings(
                                          s.copyWith(
                                            mode: GameMode.solo,
                                            mapId: m.id,
                                          ),
                                        ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SegmentedBar<RaceLength>(
                              compact: true,
                              value: s.length,
                              options:
                                  const <({RaceLength value, String label})>[
                                    (value: RaceLength.short, label: 'Short'),
                                    (
                                      value: RaceLength.standard,
                                      label: 'Standard',
                                    ),
                                    (value: RaceLength.long, label: 'Long'),
                                  ],
                              onChanged: (l) => lobbyNotifier.updateRoomSettings(
                                s.copyWith(length: l),
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          SegmentedBar<TrackLevel>(
                            compact: true,
                            value: s.track,
                            options:
                                const <({TrackLevel value, String label})>[
                                  (value: TrackLevel.easy, label: 'Easy'),
                                  (value: TrackLevel.normal, label: 'Normal'),
                                  (value: TrackLevel.hard, label: 'Hard'),
                                  (value: TrackLevel.insane, label: 'Insane'),
                                ],
                            onChanged: (t) => lobbyNotifier.updateRoomSettings(
                              s.copyWith(track: t),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SegmentedBar<RaceStyle>(
                            compact: true,
                            value: s.style,
                            options: const <({RaceStyle value, String label})>[
                              (value: RaceStyle.arcade, label: 'Arcade'),
                              (value: RaceStyle.gravity, label: 'Classic'),
                            ],
                            onChanged: (st) => lobbyNotifier.updateRoomSettings(
                              s.copyWith(style: st),
                            ),
                          ),
                          if (s.style == RaceStyle.arcade) ...<Widget>[
                            const SizedBox(height: 6),
                            SegmentedBar<bool>(
                              compact: true,
                              value: s.skills,
                              options: const <({bool value, String label})>[
                                (value: true, label: 'Orbs on'),
                                (value: false, label: 'Clean racing'),
                              ],
                              onChanged: (sk) =>
                                  lobbyNotifier.updateRoomSettings(
                                    s.copyWith(skills: sk),
                                  ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Row(
                            children: <Widget>[
                              const Text(
                                'AI Bots:',
                                style: TextStyle(
                                  fontFamily: LutangaiFonts.mono,
                                  fontSize: 11,
                                  color: LutangaiColors.muted,
                                ),
                              ),
                              const SizedBox(width: 8),
                              StepCounter(
                                value: s.bots,
                                min: 0,
                                max: (maxRunners - lobby.members.length).clamp(
                                  0,
                                  7,
                                ),
                                onChanged: (b) => lobbyNotifier
                                    .updateRoomSettings(s.copyWith(bots: b)),
                              ),
                            ],
                          ),
                          if (s.bots > 0) ...<Widget>[
                            const SizedBox(height: 6),
                            SegmentedBar<Difficulty>(
                              compact: true,
                              value: s.difficulty,
                              options:
                                  const <({Difficulty value, String label})>[
                                    (value: Difficulty.easy, label: 'Easy'),
                                    (value: Difficulty.normal, label: 'Normal'),
                                    (value: Difficulty.hard, label: 'Hard'),
                                    (value: Difficulty.expert, label: 'Expert'),
                                  ],
                              onChanged: (d) =>
                                  lobbyNotifier.updateRoomSettings(
                                    s.copyWith(difficulty: d),
                                  ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 10),
                        const Text(
                          'YOUR NICKNAME & RUNNER',
                          style: TextStyle(
                            fontFamily: LutangaiFonts.mono,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: LutangaiColors.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: TextField(
                                controller: _nicknameController,
                                maxLength: 12,
                                cursorColor: LutangaiColors.accentHi,
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.sans,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  height: 1.25,
                                  color: LutangaiColors.text,
                                ),
                                decoration: const InputDecoration(
                                  isDense: false,
                                  counterText: '',
                                  filled: true,
                                  fillColor: LutangaiColors.bg2,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                  hintText: 'Nickname',
                                  hintStyle: TextStyle(
                                    color: LutangaiColors.muted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.zero,
                                    borderSide: BorderSide(
                                      color: LutangaiColors.surfaceHi,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.zero,
                                    borderSide: BorderSide(
                                      color: LutangaiColors.accent,
                                      width: 1.5,
                                    ),
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.zero,
                                  ),
                                ),
                                onChanged: (v) {
                                  final trimmed = v.trim();
                                  // Keep mid-edit clears local; only publish
                                  // non-empty names so peers/roster update live.
                                  if (trimmed.isEmpty) return;
                                  final current = ref.read(profileProvider);
                                  if (current.nickname == trimmed ||
                                      (trimmed.length > 12
                                          ? trimmed.substring(0, 12)
                                          : trimmed) ==
                                          current.nickname) {
                                    return;
                                  }
                                  ref
                                      .read(profileProvider.notifier)
                                      .setNickname(trimmed);
                                },
                                onSubmitted: (v) => ref
                                    .read(profileProvider.notifier)
                                    .setNickname(v),
                              ),
                            ),
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: () => ref
                                  .read(profileProvider.notifier)
                                  .setNickname(_nicknameController.text),
                              child: const Text('Apply'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final ch in CharacterCatalog.all)
                              ChoiceChip(
                                label: Text(
                                  ch.name,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                visualDensity: VisualDensity.compact,
                                selected: profile.charId == ch.id,
                                selectedColor: ch.color,
                                labelStyle: TextStyle(
                                  color: profile.charId == ch.id
                                      ? LutangaiColors.ink
                                      : LutangaiColors.text,
                                  fontWeight: FontWeight.w700,
                                ),
                                onSelected: (_) {
                                  ref
                                      .read(profileProvider.notifier)
                                      .selectCharacter(ch.id);
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (lobby.isHost) ...<Widget>[
                  ArcadeButton(
                    label: 'Start Race',
                    onPressed: lobby.canStartRace
                        ? () {
                            ref.read(audioServiceProvider).playSfx('click');
                            lobbyNotifier.startOnlineRace();
                          }
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hostStartHint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: LutangaiFonts.sans,
                      fontSize: 11,
                      color: LutangaiColors.muted,
                    ),
                  ),
                ] else ...<Widget>[
                  ArcadeButton(
                    label: lobby.ready ? 'Ready · tap to cancel' : 'Ready up',
                    variant: lobby.ready
                        ? ArcadeButtonVariant.secondary
                        : ArcadeButtonVariant.primary,
                    onPressed: lobby.racing
                        ? null
                        : () {
                            ref.read(audioServiceProvider).playSfx('click');
                            lobbyNotifier.toggleReady();
                          },
                  ),
                  const SizedBox(height: 4),
                  Text(
                    lobby.ready
                        ? 'Waiting for the host to start the race…'
                        : 'Ready up so the host can start.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: LutangaiFonts.sans,
                      fontSize: 11,
                      color: LutangaiColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReachableAddressesPanel extends StatelessWidget {
  const _ReachableAddressesPanel({
    required this.addresses,
    required this.port,
    required this.scanning,
    required this.onRefresh,
    required this.onSelect,
    this.selectedIp = '',
  });

  final List<LanAddressInfo> addresses;
  final int port;
  final bool scanning;
  final VoidCallback onRefresh;
  final ValueChanged<String> onSelect;
  final String selectedIp;

  @override
  Widget build(BuildContext context) {
    final preferred = LanNetworkInfo.preferredLanAddress(addresses);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: LutangaiColors.bg2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.wifi, size: 18, color: LutangaiColors.accent),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'WI-FI / HOTSPOT IPS (TAP TO USE)',
                  style: TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: LutangaiColors.muted,
                  ),
                ),
              ),
              IconButton(
                onPressed: scanning ? null : onRefresh,
                tooltip: 'Refresh LAN IPs',
                icon: Icon(
                  Icons.refresh,
                  size: 18,
                  color: scanning ? LutangaiColors.muted : LutangaiColors.accent,
                ),
              ),
            ],
          ),
          if (addresses.isEmpty)
            const Text(
              'No Wi-Fi / hotspot IPv4 detected yet. Connect both devices to the same Wi-Fi router or mobile hotspot.',
              style: TextStyle(
                fontFamily: LutangaiFonts.mono,
                fontSize: 12,
                color: LutangaiColors.muted,
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final a in addresses)
                  InkWell(
                    onTap: () => onSelect(a.address),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      color: a.address == selectedIp ||
                              (selectedIp.isEmpty &&
                                  a.address == preferred?.address)
                          ? LutangaiColors.accent
                          : LutangaiColors.surface,
                      child: Text(
                        '${a.address}:$port · ${a.transportLabel}',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: a.address == selectedIp ||
                                  (selectedIp.isEmpty &&
                                      a.address == preferred?.address)
                              ? LutangaiColors.ink
                              : LutangaiColors.text,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _LobbyMemberTile extends StatelessWidget {
  const _LobbyMemberTile({required this.member});
  final LobbyMember member;

  @override
  Widget build(BuildContext context) {
    final ch = CharacterCatalog.byId(member.charId);
    final statusBg = member.away
        ? LutangaiColors.danger.withValues(alpha: 0.22)
        : member.ready
        ? LutangaiColors.success.withValues(alpha: 0.2)
        : LutangaiColors.surface;
    final statusText = member.away
        ? 'RECONNECTING'
        : member.ready
        ? 'READY'
        : 'WAITING';
    final statusColor = member.away
        ? LutangaiColors.danger
        : member.ready
        ? LutangaiColors.success
        : LutangaiColors.muted;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          RunnerSprite(
            key: ValueKey<String>('lobby-sprite-${member.id}-${member.charId}'),
            charId: member.charId,
            pose: member.ready ? RunnerPose.ready : RunnerPose.idle,
            scale: 1.6,
            animate: false,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        member.name,
                        key: ValueKey<String>(
                          'lobby-name-${member.id}-${member.name}',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.sans,
                          fontWeight: FontWeight.w700,
                          color: LutangaiColors.text,
                        ),
                      ),
                    ),
                    if (member.isHost) ...<Widget>[
                      const SizedBox(width: 6),
                      const Text(
                        'HOST',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: LutangaiColors.accent,
                        ),
                      ),
                    ],
                    if (member.isSelf) ...<Widget>[
                      const SizedBox(width: 6),
                      const Text(
                        'YOU',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: LutangaiColors.text,
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  ch.name,
                  style: TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 11,
                    color: ch.color,
                  ),
                ),
              ],
            ),
          ),
          if (member.ping != null)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                '${member.ping} ms',
                style: TextStyle(
                  fontFamily: LutangaiFonts.mono,
                  fontSize: 11,
                  color: member.quality == ConnectionQuality.good
                      ? LutangaiColors.success
                      : member.quality == ConnectionQuality.poor
                      ? LutangaiColors.danger
                      : LutangaiColors.accent,
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            color: statusBg,
            child: Text(
              statusText,
              style: TextStyle(
                fontFamily: LutangaiFonts.mono,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: LutangaiColors.bg2,
          border: Border.all(color: LutangaiColors.surface),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: LutangaiColors.accent, size: 26),
            const SizedBox(height: 8),
            Text(
              title.toUpperCase(),
              style: const TextStyle(
                fontFamily: LutangaiFonts.display,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
                color: LutangaiColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 12,
                color: LutangaiColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HostField extends StatelessWidget {
  const _HostField({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontFamily: LutangaiFonts.display,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              fontStyle: FontStyle.italic,
              color: LutangaiColors.muted,
            ),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

class _ServerSettingsCard extends StatefulWidget {
  const _ServerSettingsCard({
    required this.config,
    required this.health,
    required this.checking,
    required this.onSave,
    required this.onCheck,
    required this.onReset,
    required this.onClose,
  });

  final ServerConfigModel config;
  final ServerHealthModel? health;
  final bool checking;
  final ValueChanged<ServerConfigModel> onSave;
  final ValueChanged<ServerConfigModel> onCheck;
  final VoidCallback onReset;
  final VoidCallback onClose;

  @override
  State<_ServerSettingsCard> createState() => _ServerSettingsCardState();
}

class _ServerSettingsCardState extends State<_ServerSettingsCard> {
  late final TextEditingController _signalCtrl;
  late bool _secure;

  @override
  void initState() {
    super.initState();
    _signalCtrl = TextEditingController(text: widget.config.signal);
    _secure = widget.config.secure;
  }

  @override
  void dispose() {
    _signalCtrl.dispose();
    super.dispose();
  }

  ServerConfigModel _currentConfig() =>
      widget.config.copyWith(signal: _signalCtrl.text.trim(), secure: _secure);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Container(
            padding: const EdgeInsets.all(20),
            color: LutangaiColors.bg2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text(
                      'SERVER SETTINGS',
                      style: TextStyle(
                        fontFamily: LutangaiFonts.display,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        fontStyle: FontStyle.italic,
                        color: LutangaiColors.accent,
                      ),
                    ),
                    IconButton(
                      onPressed: widget.onClose,
                      icon: const Icon(
                        Icons.close,
                        color: LutangaiColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _signalCtrl,
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    color: LutangaiColors.text,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Online WSS Host (play.example.com) or LAN Relay (192.168.1.42:8080)',
                    hintText: 'play.lutangai.example or 192.168.43.1:8080',
                    filled: true,
                    fillColor: LutangaiColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'Require HTTPS / WSS (TLS) — always enforced for online non-LAN hosts',
                        style: TextStyle(
                          fontSize: 12,
                          color: LutangaiColors.text,
                        ),
                      ),
                    ),
                    Switch(
                      value: _secure,
                      activeThumbColor: LutangaiColors.accent,
                      onChanged: (v) => setState(() => _secure = v),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Compatible with LUTANGAI Node.js /ws relay & Native LAN Host (/ws + /health). PeerJS is not required.',
                  style: TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 11,
                    color: LutangaiColors.muted,
                  ),
                ),
                if (widget.health != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    color: LutangaiColors.bg,
                    child: Text(
                      widget.health!.message,
                      style: TextStyle(
                        fontFamily: LutangaiFonts.mono,
                        fontSize: 12,
                        color: widget.health!.ok
                            ? LutangaiColors.success
                            : LutangaiColors.accent,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ArcadeButton(
                      label: 'Save',
                      size: ArcadeButtonSize.sm,
                      onPressed: () => widget.onSave(_currentConfig()),
                    ),
                    ArcadeButton(
                      label: widget.checking ? 'Checking…' : 'Check Server',
                      variant: ArcadeButtonVariant.secondary,
                      size: ArcadeButtonSize.sm,
                      onPressed: widget.checking
                          ? null
                          : () => widget.onCheck(_currentConfig()),
                    ),
                    ArcadeButton(
                      label: 'Reset Defaults',
                      variant: ArcadeButtonVariant.secondary,
                      size: ArcadeButtonSize.sm,
                      onPressed: () {
                        _signalCtrl.clear();
                        setState(() => _secure = false);
                        widget.onReset();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
