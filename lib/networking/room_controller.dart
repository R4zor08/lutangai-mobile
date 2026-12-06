import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../characters/character_catalog.dart';
import '../config/game_constants.dart';
import '../models/enums.dart';
import '../models/race_config_model.dart';
import '../models/race_ui_models.dart';
import '../utilities/rng.dart';
import 'lan_network_info.dart';
import 'native_lan_host.dart';
import 'network_defaults.dart';
import 'protocol.dart';
import 'room_transport.dart';

const int maxRunners = NetworkDefaults.maxRunners;
const int _maxQueuedGuestInputs = 256;
const int _maxQueuedGeometry = 32;
const int _maxQueuedSnapshots = 64;

const List<String> _aiNames = <String>[
  'Tala',
  'Kidlat',
  'Alon',
  'Bolt',
  'Ulan',
  'Dagat',
  'Sinag',
  'Himpapawid',
  'Bituin',
  'Lakas',
  'Hangin',
  'Bagyo',
  'Talim',
  'Sikat',
  'Diwa',
  'Agos',
];

enum RoomStatus { idle, connecting, lobby, error }

typedef RoomTransportFactory = FutureOr<RoomTransport> Function(
  ConnectionMode mode, {
  required bool isHost,
});

class QueuedGuestInput {
  const QueuedGuestInput({
    required this.id,
    required this.seq,
    required this.tick,
    required this.action,
    this.emote,
  });

  final String id;
  final int seq;
  final int tick;
  final InputAction action;
  final int? emote;

  BufferedInput toBuffered() =>
      BufferedInput(seq: seq, tick: tick, action: action, emote: emote);
}

class QueuedSnapshot {
  const QueuedSnapshot({required this.msg, required this.receivedAtMs});

  final SnapshotMsg msg;
  final double receivedAtMs;
}

class RoomSnapshot {
  const RoomSnapshot({
    this.status = RoomStatus.idle,
    this.network = ConnectionMode.lan,
    this.transportKind,
    this.isHost = false,
    this.code = '',
    this.selfId = '',
    this.members = const <LobbyMember>[],
    this.settings = const RoomSettingsModel(),
    this.error,
    this.closedReason,
    this.race,
    this.racing = false,
    this.rematch = const <String>[],
    this.away = const <String>[],
    this.reconnecting = false,
    this.ping,
    this.quality,
    this.rejected = 0,
    this.boundPort,
    this.usedAlternativePort = false,
    this.localAddresses = const <LanAddressInfo>[],
    this.primaryJoinAddress,
    this.wsEndpoint,
    this.remoteGenMismatch = false,
    this.anyGuestGenMismatch = false,
  });

  final RoomStatus status;
  final ConnectionMode network;
  final TransportKind? transportKind;
  final bool isHost;
  final String code;
  final String selfId;
  final List<LobbyMember> members;
  final RoomSettingsModel settings;
  final String? error;
  final String? closedReason;
  final RaceStart? race;
  final bool racing;
  final List<String> rematch;
  final List<String> away;
  final bool reconnecting;
  final int? ping;
  final ConnectionQuality? quality;
  final int rejected;
  final int? boundPort;
  final bool usedAlternativePort;
  final List<LanAddressInfo> localAddresses;
  final String? primaryJoinAddress;
  final String? wsEndpoint;
  final bool remoteGenMismatch;
  final bool anyGuestGenMismatch;

  bool get allReady => members.every((m) => m.isHost || m.ready);

  int get totalRacers => (members.length + settings.bots).clamp(0, maxRunners);

  bool get canStartRace =>
      isHost &&
      status == RoomStatus.lobby &&
      !racing &&
      members.length >= 2 &&
      allReady;

  RoomSnapshot copyWith({
    RoomStatus? status,
    ConnectionMode? network,
    TransportKind? transportKind,
    bool clearTransport = false,
    bool? isHost,
    String? code,
    String? selfId,
    List<LobbyMember>? members,
    RoomSettingsModel? settings,
    String? error,
    bool clearError = false,
    String? closedReason,
    bool clearClosedReason = false,
    RaceStart? race,
    bool clearRace = false,
    bool? racing,
    List<String>? rematch,
    List<String>? away,
    bool? reconnecting,
    int? ping,
    bool clearPing = false,
    ConnectionQuality? quality,
    bool clearQuality = false,
    int? rejected,
    int? boundPort,
    bool clearBoundPort = false,
    bool? usedAlternativePort,
    List<LanAddressInfo>? localAddresses,
    String? primaryJoinAddress,
    bool clearPrimaryJoinAddress = false,
    String? wsEndpoint,
    bool clearWsEndpoint = false,
    bool? remoteGenMismatch,
    bool? anyGuestGenMismatch,
  }) {
    return RoomSnapshot(
      status: status ?? this.status,
      network: network ?? this.network,
      transportKind: clearTransport
          ? null
          : (transportKind ?? this.transportKind),
      isHost: isHost ?? this.isHost,
      code: code ?? this.code,
      selfId: selfId ?? this.selfId,
      members: members ?? this.members,
      settings: settings ?? this.settings,
      error: clearError ? null : (error ?? this.error),
      closedReason: clearClosedReason
          ? null
          : (closedReason ?? this.closedReason),
      race: clearRace ? null : (race ?? this.race),
      racing: racing ?? this.racing,
      rematch: rematch ?? this.rematch,
      away: away ?? this.away,
      reconnecting: reconnecting ?? this.reconnecting,
      ping: clearPing ? null : (ping ?? this.ping),
      quality: clearQuality ? null : (quality ?? this.quality),
      rejected: rejected ?? this.rejected,
      boundPort: clearBoundPort ? null : (boundPort ?? this.boundPort),
      usedAlternativePort: usedAlternativePort ?? this.usedAlternativePort,
      localAddresses: localAddresses ?? this.localAddresses,
      primaryJoinAddress: clearPrimaryJoinAddress
          ? null
          : (primaryJoinAddress ?? this.primaryJoinAddress),
      wsEndpoint: clearWsEndpoint ? null : (wsEndpoint ?? this.wsEndpoint),
      remoteGenMismatch: remoteGenMismatch ?? this.remoteGenMismatch,
      anyGuestGenMismatch: anyGuestGenMismatch ?? this.anyGuestGenMismatch,
    );
  }
}

/// Manages multiplayer lobby rooms, host-authoritative input validation,
/// snapshot queuing, clock synchronization, disconnection grace, and
/// token-based mid-race reconnection across Native LAN Host and Online WSS.
class RoomController extends ChangeNotifier {
  RoomController({
    this.transportFactoryOverride,
    this.createTimeout = const Duration(seconds: 12),
    this.joinTimeout = const Duration(seconds: 15),
    this.graceTimeout = const Duration(seconds: 20),
    this.maxReconnectAttempts = 5,
  });

  static const int startLeadMs = 1500;

  final RoomTransportFactory? transportFactoryOverride;
  final Duration createTimeout;
  final Duration joinTimeout;
  final Duration graceTimeout;
  final int maxReconnectAttempts;

  final Random _rng = Random.secure();
  final Stopwatch _mono = Stopwatch()..start();

  RoomSnapshot _snap = const RoomSnapshot();
  RoomSnapshot get snapshot => _snap;

  RoomTransport? _transport;
  int _sessionGen = 0;
  Timer? _connectTimer;
  Timer? _retryTimer;
  Timer? _pingBurstTimer;
  Timer? _pingSlowTimer;
  bool _hostOpen = false;
  bool _disposed = false;

  // Host tracking
  int _hostTickRef = 0;
  final Map<String, String> _guestConn = <String, String>{};
  final Map<String, String> _alias = <String, String>{};
  final Map<String, String> _tokens = <String, String>{};
  final Map<String, Timer> _graceTimers = <String, Timer>{};
  final Set<String> _departed = <String>{};
  final Set<String> _mismatchedGuests = <String>{};
  final InputGuard _inputGuard = InputGuard();

  // Queued race network data
  final List<QueuedGuestInput> _incomingInputs = <QueuedGuestInput>[];
  final List<QueuedSnapshot> _incomingSnapshots = <QueuedSnapshot>[];
  final List<GeometryMsg> _incomingGeometry = <GeometryMsg>[];

  // Guest reconnection & connection config
  String _token = '';
  String _profileName = 'Runner';
  String _profileCharId = 'blaze';
  String _activeServerEndpoint = '';
  int _activeLanHostPort = NetworkDefaults.defaultNativeLanPort;
  bool _activeAllowAltPort = true;
  bool _activeEnableUdpDiscovery = true;
  bool _activeUseExternalRelay = false;
  bool _activeLoopbackOnly = false;

  // Clock synchronization
  int _clockOffsetMs = 0;
  final List<PingSample> _pings = <PingSample>[];

  /// Shared host-synced clock in milliseconds since epoch.
  int get netNowMs => DateTime.now().millisecondsSinceEpoch + _clockOffsetMs;

  Set<String> get departedIds => Set<String>.unmodifiable(_departed);
  int get debugPendingInputs => _incomingInputs.length;
  int get debugPendingSnapshots => _incomingSnapshots.length;
  int get debugPendingGeometry => _incomingGeometry.length;
  int get debugClockPingSamples => _pings.length;

  void _emit(RoomSnapshot next) {
    if (_disposed) return;
    _snap = next;
    notifyListeners();
  }

  String _makeCode() {
    final buf = StringBuffer();
    for (var i = 0; i < 5; i++) {
      buf.write(roomCodeAlphabet[_rng.nextInt(roomCodeAlphabet.length)]);
    }
    return buf.toString();
  }

  String _makeToken() {
    final hex = List<String>.generate(
      10,
      (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return '$hex${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
  }

  void _clearTimers() {
    _connectTimer?.cancel();
    _connectTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _pingBurstTimer?.cancel();
    _pingBurstTimer = null;
    _pingSlowTimer?.cancel();
    _pingSlowTimer = null;
  }

  Future<void> _teardown({bool delayDestroy = false}) async {
    _sessionGen++;
    _clearTimers();
    final old = _transport;
    _transport = null;
    if (old != null) {
      if (delayDestroy) {
        unawaited(
          Future<void>.delayed(const Duration(milliseconds: 40), old.destroy),
        );
      } else {
        await old.destroy();
      }
    }
    _hostOpen = false;
    _incomingInputs.clear();
    _incomingSnapshots.clear();
    _incomingGeometry.clear();
    _departed.clear();
    _mismatchedGuests.clear();
    _hostTickRef = 0;
    _guestConn.clear();
    _alias.clear();
    _tokens.clear();
    for (final timer in _graceTimers.values) {
      timer.cancel();
    }
    _graceTimers.clear();
    _inputGuard.reset();
    _pings.clear();
    _clockOffsetMs = 0;
  }

  void _fail(String message, {bool hostClosed = false}) {
    unawaited(_teardown());
    _emit(
      _snap.copyWith(
        status: RoomStatus.error,
        error: message,
        closedReason: hostClosed ? message : null,
        clearClosedReason: !hostClosed,
        members: const <LobbyMember>[],
        clearRace: true,
        racing: false,
        clearTransport: true,
        away: const <String>[],
        reconnecting: false,
        clearBoundPort: true,
        usedAlternativePort: false,
        localAddresses: const <LanAddressInfo>[],
        clearPrimaryJoinAddress: true,
        anyGuestGenMismatch: false,
      ),
    );
  }

  Future<RoomTransport> _buildTransport(
    ConnectionMode network, {
    required bool isHost,
  }) async {
    final override = transportFactoryOverride;
    if (override != null) {
      return await override(network, isHost: isHost);
    }

    if (network == ConnectionMode.lan) {
      if (isHost && !_activeUseExternalRelay) {
        if (!NativeLanHostServer.isSupported) {
          throw StateError(
            'Web browsers cannot bind a native TCP/WebSocket server directly. '
            'Host from Android or Windows, or configure a custom LAN relay server.',
          );
        }
        return NativeHostRoomTransport(
          hostConfig: NativeHostStartConfig(
            port: _activeLanHostPort,
            allowAlternativePort: _activeAllowAltPort,
            loopbackOnly: _activeLoopbackOnly,
          ),
          enableUdpDiscovery: _activeEnableUdpDiscovery && !_activeLoopbackOnly,
          initialHostName: _profileName,
          initialMapId: _snap.settings.mapId,
        );
      }

      final wsUrl = NetworkDefaults.serverWsUrl(
        _activeServerEndpoint,
        defaultPort: _activeLanHostPort,
        requireTls: false,
      );
      if (wsUrl.isEmpty) {
        throw StateError(
          'LAN join needs the host IP address and port (e.g. 192.168.43.1:8080). '
          'Put every device on the same Wi-Fi or mobile hotspot.',
        );
      }
      return WsRelayRoomTransport(wsUrl);
    }

    // Online multiplayer: reuse compatible Node.js /ws backend over secure WSS.
    final wsUrl = NetworkDefaults.serverWsUrl(
      _activeServerEndpoint,
      requireTls: true,
    );
    if (wsUrl.isEmpty) {
      throw StateError(
        'Online multiplayer requires a secure server URL (https:// or wss://) '
        'configured under Server Settings.',
      );
    }
    return WsRelayRoomTransport(wsUrl);
  }

  // ---------------------------------------------------------------------------
  // Host API
  // ---------------------------------------------------------------------------

  Future<void> createRoom({
    required String name,
    required String charId,
    ConnectionMode network = ConnectionMode.lan,
    int port = NetworkDefaults.defaultNativeLanPort,
    bool allowAlternativePort = true,
    bool enableUdpDiscovery = true,
    String externalRelayAddress = '',
    bool useExternalRelay = false,
    bool loopbackOnly = false,
    RoomSettingsModel? initialSettings,
    int attempt = 0,
  }) async {
    await _teardown();
    final gen = _sessionGen;
    final code = _makeCode();

    _profileName = cleanPlayerName(name);
    _profileCharId = cleanCharacterId(charId);
    _activeLanHostPort = NetworkDefaults.normalizePort(
      port,
      fallback: NetworkDefaults.defaultNativeLanPort,
    );
    _activeAllowAltPort = allowAlternativePort;
    _activeEnableUdpDiscovery = enableUdpDiscovery;
    _activeServerEndpoint = externalRelayAddress.trim();
    _activeUseExternalRelay = useExternalRelay;
    _activeLoopbackOnly = loopbackOnly;

    final nextSettings = initialSettings ?? _snap.settings;

    _emit(
      _snap.copyWith(
        status: RoomStatus.connecting,
        network: network,
        clearTransport: true,
        isHost: true,
        code: code,
        clearError: true,
        clearClosedReason: true,
        members: const <LobbyMember>[],
        clearRace: true,
        racing: false,
        settings: nextSettings,
        rejected: 0,
        clearPing: true,
        clearQuality: true,
        away: const <String>[],
        rematch: const <String>[],
        reconnecting: false,
        clearBoundPort: true,
        usedAlternativePort: false,
        localAddresses: const <LanAddressInfo>[],
        clearPrimaryJoinAddress: true,
        remoteGenMismatch: false,
        anyGuestGenMismatch: false,
      ),
    );

    _connectTimer = Timer(createTimeout, () {
      if (gen != _sessionGen) return;
      _fail(
        network == ConnectionMode.lan
            ? 'Could not start the local LAN room server on port $_activeLanHostPort.'
            : 'Could not reach the online LUTANGAI server at $_activeServerEndpoint.',
      );
    });

    final RoomTransport tr;
    try {
      tr = await _buildTransport(network, isHost: true);
    } catch (err) {
      if (gen == _sessionGen) {
        _fail(err.toString());
      }
      return;
    }

    if (gen != _sessionGen) {
      await tr.destroy();
      return;
    }

    _transport = tr;
    _emit(_snap.copyWith(transportKind: tr.kind));

    tr.create(
      code,
      TransportCallbacks(
        onReady:
            ({
              required String selfId,
              required String code,
              String? hostId,
              bool reconnected = false,
            }) {
              if (gen != _sessionGen) return;
              _connectTimer?.cancel();
              _connectTimer = null;

              final hostMember = LobbyMember(
                id: selfId,
                name: _profileName,
                charId: _profileCharId,
                isHost: true,
                isSelf: true,
                ready: true,
                ping: 0,
                quality: ConnectionQuality.good,
              );

              final boundPort = tr.boundPort;
              final localAddresses = tr.localAddresses;
              final primaryJoin = tr.primaryJoinAddress;
              final endpoint = primaryJoin != null
                  ? 'ws://$primaryJoin/ws'
                  : (_activeServerEndpoint.isNotEmpty
                        ? NetworkDefaults.serverWsUrl(
                            _activeServerEndpoint,
                            defaultPort: boundPort ?? _activeLanHostPort,
                            requireTls: network == ConnectionMode.internet,
                          )
                        : null);

              _emit(
                _snap.copyWith(
                  status: RoomStatus.lobby,
                  code: code,
                  selfId: selfId,
                  members: <LobbyMember>[hostMember],
                  boundPort: boundPort,
                  usedAlternativePort: tr.usedAlternativePort,
                  localAddresses: localAddresses,
                  primaryJoinAddress: primaryJoin,
                  wsEndpoint: endpoint,
                ),
              );
              _refreshDiscoveryBeacon();
            },
        onPeerOpen: (_, _) {},
        onPeerClose: (connId, transient) {
          if (gen != _sessionGen) return;
          _guestGone(connId, transient);
        },
        onData: (connId, raw) {
          if (gen != _sessionGen) return;
          final msg = NetMsg.parse(raw);
          if (msg != null) _onHostData(connId, msg);
        },
        onHostClosed: (_) {},
        onError: ({required String type, String? message}) {
          if (gen != _sessionGen) return;
          if (type == 'unavailable-id' && attempt < 3) {
            unawaited(
              createRoom(
                name: name,
                charId: charId,
                network: network,
                port: port,
                allowAlternativePort: allowAlternativePort,
                enableUdpDiscovery: enableUdpDiscovery,
                externalRelayAddress: externalRelayAddress,
                useExternalRelay: useExternalRelay,
                loopbackOnly: loopbackOnly,
                initialSettings: nextSettings,
                attempt: attempt + 1,
              ),
            );
            return;
          }
          if (_snap.status == RoomStatus.lobby &&
              type != 'network' &&
              type != 'server-error') {
            return;
          }
          _fail(message ?? 'Could not open the multiplayer room. Try again.');
        },
      ),
    );
  }

  double _hostRaceTime() {
    final r = _snap.race;
    if (r == null || r.startAt == null || r.startAt! <= 0) return 0;
    final lineup = r.humans.length + r.bots.length >= 2 ? lineupTimeSeconds : 0;
    return (netNowMs - r.startAt!) / 1000.0 - lineup - goAfterSeconds;
  }

  int _currentHostTick() {
    final est = max(0, (_hostRaceTime() / GameConstants.dt).round());
    return max(_hostTickRef, est);
  }

  void setHostTick(int tick) {
    _hostTickRef = tick;
  }

  void _onHostData(String connId, NetMsg msg) {
    final from = _alias[connId] ?? connId;
    final known = _guestConn[from] == connId;

    if (msg is PingMsg) {
      _transport?.sendToPeer(
        connId,
        PongMsg(
          t0: msg.t0,
          host: DateTime.now().millisecondsSinceEpoch.toDouble(),
        ).toJson(),
      );
      if (known && msg.rtt != null) {
        final pingVal = msg.rtt!.round();
        final q = qualityForPing(pingVal);
        final curIdx = _snap.members.indexWhere((x) => x.id == from);
        if (curIdx >= 0) {
          final cur = _snap.members[curIdx];
          if (cur.ping == null ||
              (cur.ping! - pingVal).abs() >= 8 ||
              cur.quality != q) {
            final updated = List<LobbyMember>.from(_snap.members);
            updated[curIdx] = cur.copyWith(ping: pingVal, quality: q);
            _emit(_snap.copyWith(members: updated));
            if (!_snap.racing) _broadcastRoster();
          }
        }
      }
      return;
    }

    if (msg is HelloMsg) {
      final tok = msg.token ?? '';
      final prev = tok.isNotEmpty ? _tokens[tok] : null;
      if (prev != null && _snap.members.any((x) => x.id == prev)) {
        _graceTimers.remove(prev)?.cancel();
        _alias[connId] = prev;
        final oldConn = _guestConn[prev];
        _guestConn[prev] = connId;
        if (oldConn != null && oldConn != connId) {
          _transport?.closePeer(oldConn);
        }
        _departed.remove(prev);
        if (msg.genVersion != GameConstants.genVersion) {
          _mismatchedGuests.add(prev);
        } else {
          _mismatchedGuests.remove(prev);
        }
        final nextAway = _snap.away
            .where((x) => x != prev)
            .toList(growable: false);
        _emit(
          _snap.copyWith(
            away: nextAway,
            members: _snap.members
                .map((m) => m.id == prev ? m.copyWith(away: false) : m)
                .toList(growable: false),
            anyGuestGenMismatch: _mismatchedGuests.isNotEmpty,
          ),
        );
        _transport?.sendToPeer(
          connId,
          WelcomeMsg(id: prev, race: _snap.racing ? _snap.race : null).toJson(),
        );
        _broadcastRoster();
        return;
      }

      if (connId.startsWith('bot-')) {
        _transport?.sendToPeer(connId, const FullMsg().toJson());
        Timer(
          const Duration(milliseconds: 300),
          () => _transport?.closePeer(connId),
        );
        return;
      }

      if (_snap.racing) {
        _transport?.sendToPeer(connId, const BusyMsg().toJson());
        Timer(
          const Duration(milliseconds: 300),
          () => _transport?.closePeer(connId),
        );
        return;
      }

      if (_snap.members.length >= maxRunners) {
        _transport?.sendToPeer(connId, const FullMsg().toJson());
        Timer(
          const Duration(milliseconds: 300),
          () => _transport?.closePeer(connId),
        );
        return;
      }

      _guestConn[connId] = connId;
      if (tok.isNotEmpty) _tokens[tok] = connId;
      if (msg.genVersion != GameConstants.genVersion) {
        _mismatchedGuests.add(connId);
      }

      final nextMembers = <LobbyMember>[
        ..._snap.members.where((x) => x.id != connId),
        LobbyMember(
          id: connId,
          name: cleanPlayerName(msg.name),
          charId: cleanCharacterId(msg.charId),
          isHost: false,
          isSelf: false,
          ready: false,
        ),
      ];
      final clampedBots = min(
        _snap.settings.bots,
        max(0, maxRunners - nextMembers.length),
      );
      _emit(
        _snap.copyWith(
          members: nextMembers,
          settings: _snap.settings.copyWith(bots: clampedBots),
          anyGuestGenMismatch: _mismatchedGuests.isNotEmpty,
        ),
      );
      _transport?.sendToPeer(
        connId,
        WelcomeMsg(id: connId, race: null).toJson(),
      );
      _broadcastRoster();
      return;
    }

    if (!known) return;

    if (msg is ProfileMsg) {
      final updated = _snap.members
          .map(
            (x) => x.id == from
                ? x.copyWith(
                    name: cleanPlayerName(msg.name),
                    charId: cleanCharacterId(msg.charId),
                  )
                : x,
          )
          .toList(growable: false);
      _emit(_snap.copyWith(members: updated));
      _broadcastRoster();
    } else if (msg is ReadyMsg) {
      final updated = _snap.members
          .map((x) => x.id == from ? x.copyWith(ready: msg.ready) : x)
          .toList(growable: false);
      _emit(_snap.copyWith(members: updated));
      _broadcastRoster();
    } else if (msg is InputMsg) {
      final race = _snap.race;
      if (race == null || msg.seed != race.seed) return;
      if (!race.humans.any((h) => h.id == from)) return;
      final verdict = _inputGuard.accept(
        from,
        msg,
        _currentHostTick(),
        DateTime.now().millisecondsSinceEpoch,
      );
      if (!verdict.ok) {
        _rejectInput(from);
        return;
      }
      _incomingInputs.add(
        QueuedGuestInput(
          id: from,
          seq: msg.seq,
          tick: msg.tick,
          action: msg.action,
          emote: msg.emote,
        ),
      );
      if (_incomingInputs.length > _maxQueuedGuestInputs) {
        _incomingInputs.removeRange(
          0,
          _incomingInputs.length - _maxQueuedGuestInputs,
        );
      }
    } else if (msg is LeftMsg) {
      if (msg.id != from) return;
      _departed.add(from);
      for (final entry in _guestConn.entries) {
        if (entry.key != from) {
          _transport?.sendToPeer(entry.value, LeftMsg(id: from).toJson());
        }
      }
    } else if (msg is RematchMsg) {
      _addVote(from);
    }
  }

  void _rejectInput(String id) {
    _emit(_snap.copyWith(rejected: _snap.rejected + 1));
    if (_inputGuard.strikes(id) >= inputStrikeLimit &&
        !_departed.contains(id)) {
      _departed.add(id);
      _transport?.broadcast(LeftMsg(id: id).toJson());
    }
  }

  void _guestGone(String connId, bool transient) {
    final id = _alias.remove(connId) ?? connId;
    if (_guestConn[id] != connId) return;
    _guestConn.remove(id);

    final race = _snap.race;
    if (_snap.racing &&
        race != null &&
        race.humans.any((h) => h.id == id) &&
        _snap.members.any((m) => m.id == id) &&
        !_graceTimers.containsKey(id)) {
      final nextAway = <String>[..._snap.away, id];
      _emit(
        _snap.copyWith(
          away: nextAway,
          members: _snap.members
              .map((m) => m.id == id ? m.copyWith(away: true) : m)
              .toList(growable: false),
        ),
      );
      _broadcastRoster();
      _graceTimers[id] = Timer(graceTimeout, () {
        _graceTimers.remove(id);
        _dropGuest(id);
      });
      return;
    }

    _dropGuest(id);
  }

  void _dropGuest(String id) {
    final cId = _guestConn.remove(id);
    if (cId == null && !_snap.members.any((m) => m.id == id)) return;
    if (cId != null) {
      _transport?.closePeer(cId);
    }
    _departed.add(id);
    _mismatchedGuests.remove(id);
    _graceTimers.remove(id)?.cancel();

    _emit(
      _snap.copyWith(
        members: _snap.members.where((x) => x.id != id).toList(growable: false),
        rematch: _snap.rematch.where((x) => x != id).toList(growable: false),
        away: _snap.away.where((x) => x != id).toList(growable: false),
        anyGuestGenMismatch: _mismatchedGuests.isNotEmpty,
      ),
    );
    _transport?.broadcast(LeftMsg(id: id).toJson());
    _broadcastRoster();
  }

  void _addVote(String id) {
    if (_snap.rematch.contains(id)) return;
    final nextVotes = <String>[..._snap.rematch, id];
    _emit(_snap.copyWith(rematch: nextVotes));
    _broadcastRoster();
    if (_snap.members.every((m) => nextVotes.contains(m.id))) {
      _emit(
        _snap.copyWith(
          racing: false,
          members: _snap.members
              .map((m) => m.copyWith(ready: true))
              .toList(growable: false),
        ),
      );
      startRace(requireTwoHumans: false);
    }
  }

  void voteRematch() {
    if (_snap.status != RoomStatus.lobby) return;
    if (_snap.isHost) {
      _addVote(_snap.selfId);
    } else if (_hostOpen) {
      final nextVotes = <String>[
        ..._snap.rematch.where((x) => x != _snap.selfId),
        _snap.selfId,
      ];
      _emit(_snap.copyWith(rematch: nextVotes));
      _transport?.sendToHost(const RematchMsg().toJson());
    }
  }

  void _broadcastRoster() {
    _transport?.broadcast(
      RosterMsg(
        members: _snap.members,
        settings: _snap.settings,
        rematch: _snap.rematch,
        away: _snap.away,
        racing: _snap.racing,
      ).toJson(),
    );
    _refreshDiscoveryBeacon();
  }

  void _refreshDiscoveryBeacon() {
    if (!_snap.isHost || _snap.status != RoomStatus.lobby) return;
    _transport?.updateDiscoveryInfo(
      hostName: _profileName,
      mapId: _snap.settings.mode == GameMode.endless
          ? 'endless-run'
          : _snap.settings.mapId,
      playerCount: _snap.members.length,
      maxPlayers: maxRunners,
      racing: _snap.racing,
    );
  }

  void updateSettings(RoomSettingsModel nextSettings) {
    if (!_snap.isHost || _snap.racing) return;
    final clampedBots = nextSettings.bots
        .clamp(0, max(0, maxRunners - _snap.members.length))
        .toInt();
    final sanitized = nextSettings.copyWith(bots: clampedBots);
    _emit(_snap.copyWith(settings: sanitized));
    if (_snap.status == RoomStatus.lobby) {
      _broadcastRoster();
    }
  }

  bool startRace({bool requireTwoHumans = true}) {
    if (!_snap.isHost || _snap.status != RoomStatus.lobby || _snap.racing) {
      return false;
    }
    if (requireTwoHumans && _snap.members.length < 2) return false;
    if (!_snap.allReady) return false;

    final botCount = min(
      _snap.settings.bots,
      max(0, maxRunners - _snap.members.length),
    );
    if (_snap.members.length + botCount < 2) return false;

    final seed = generateMatchSeed();
    final taken = _snap.members.map((m) => m.charId).toSet();
    final free = CharacterCatalog.all
        .where((c) => !taken.contains(c.id))
        .toList(growable: false);
    final pool = free.isNotEmpty ? free : CharacterCatalog.all;
    final names = List<String>.from(_aiNames)..shuffle(_rng);

    final race = RaceStart(
      seed: seed,
      settings: _snap.settings,
      humans: _snap.members
          .map((m) => OnlineRunner(id: m.id, name: m.name, charId: m.charId))
          .toList(growable: false),
      bots: List<OnlineRunner>.generate(
        botCount,
        (i) => OnlineRunner(
          id: 'bot-$i',
          name: names[i % names.length],
          charId: pool[i % pool.length].id,
        ),
        growable: false,
      ),
      startAt: netNowMs + startLeadMs,
      genVersion: GameConstants.genVersion,
    );

    _incomingSnapshots.clear();
    _incomingInputs.clear();
    _incomingGeometry.clear();
    _departed.clear();
    _hostTickRef = 0;
    _inputGuard.reset();

    final members = _snap.members
        .map((m) => m.copyWith(ready: m.isHost))
        .toList(growable: false);

    _emit(
      _snap.copyWith(
        race: race,
        rematch: const <String>[],
        racing: true,
        members: members,
        rejected: 0,
      ),
    );

    _transport?.setRacing(true);
    _transport?.broadcast(StartMsg(race: race).toJson());
    _broadcastRoster();
    return true;
  }

  void markRaceOver() {
    if (!_snap.isHost || !_snap.racing) return;
    _emit(_snap.copyWith(racing: false));
    _transport?.setRacing(false);
    _broadcastRoster();
  }

  // ---------------------------------------------------------------------------
  // Guest API
  // ---------------------------------------------------------------------------

  Future<void> joinRoom({
    required String rawCode,
    required String name,
    required String charId,
    ConnectionMode network = ConnectionMode.lan,
    String hostAddress = '',
    int defaultLanPort = NetworkDefaults.defaultNativeLanPort,
  }) async {
    await _teardown();
    final gen = _sessionGen;
    final code = normalizeRoomCode(rawCode);
    if (code.length != 5) {
      _fail('Enter a valid 5-character room code.');
      return;
    }

    _token = _makeToken();
    _profileName = cleanPlayerName(name);
    _profileCharId = cleanCharacterId(charId);
    _activeServerEndpoint = hostAddress.trim();
    _activeLanHostPort = defaultLanPort;

    final wsUrl = network == ConnectionMode.lan
        ? NetworkDefaults.serverWsUrl(
            _activeServerEndpoint,
            defaultPort: defaultLanPort,
            requireTls: false,
          )
        : NetworkDefaults.serverWsUrl(_activeServerEndpoint, requireTls: true);

    _emit(
      _snap.copyWith(
        status: RoomStatus.connecting,
        network: network,
        clearTransport: true,
        isHost: false,
        code: code,
        clearError: true,
        clearClosedReason: true,
        members: const <LobbyMember>[],
        clearRace: true,
        racing: false,
        clearPing: true,
        clearQuality: true,
        away: const <String>[],
        rematch: const <String>[],
        reconnecting: false,
        wsEndpoint: wsUrl,
        clearBoundPort: true,
        usedAlternativePort: false,
        localAddresses: const <LanAddressInfo>[],
        clearPrimaryJoinAddress: true,
        remoteGenMismatch: false,
        anyGuestGenMismatch: false,
      ),
    );

    _connectTimer = Timer(joinTimeout, () {
      if (gen != _sessionGen) return;
      _fail(
        network == ConnectionMode.lan
            ? 'Could not reach LAN room $code at ${_activeServerEndpoint.isEmpty ? "the host IP" : _activeServerEndpoint}. '
                  'Both devices need to be on the same Wi-Fi or mobile hotspot, and some hotspots or office routers enforce client isolation.'
            : 'Could not reach online room $code. Check the code, server URL, and that the host is in the lobby.',
      );
    });

    await _connectGuest(code, network, gen, isRetry: false, attempt: 0);
  }

  Future<void> _connectGuest(
    String code,
    ConnectionMode network,
    int gen, {
    required bool isRetry,
    required int attempt,
  }) async {
    final RoomTransport tr;
    try {
      tr = await _buildTransport(network, isHost: false);
    } catch (err) {
      if (gen == _sessionGen) {
        if (isRetry) {
          _reconnect(attempt + 1);
        } else {
          _fail(err.toString());
        }
      }
      return;
    }

    if (gen != _sessionGen) {
      await tr.destroy();
      return;
    }

    _transport = tr;
    _emit(_snap.copyWith(transportKind: tr.kind));

    tr.join(
      code,
      _token,
      TransportCallbacks(
        onReady:
            ({
              required String selfId,
              required String code,
              String? hostId,
              bool reconnected = false,
            }) {
              if (gen != _sessionGen) return;
              _emit(_snap.copyWith(selfId: selfId, code: code));
            },
        onPeerOpen: (_, _) {
          if (gen != _sessionGen) return;
          _hostOpen = true;
          tr.sendToHost(
            HelloMsg(
              name: _profileName,
              charId: _profileCharId,
              token: _token,
              v: protocolVersion,
              genVersion: GameConstants.genVersion,
            ).toJson(),
          );
          _syncClock();
        },
        onData: (_, raw) {
          if (gen != _sessionGen) return;
          final msg = NetMsg.parse(raw);
          if (msg != null) _onGuestData(msg);
        },
        onPeerClose: (_, _) {
          if (gen != _sessionGen || _snap.status == RoomStatus.idle) return;
          _hostOpen = false;
          if (_snap.status == RoomStatus.lobby && _snap.racing) {
            _reconnect(attempt);
          } else {
            _fail('The host closed the room.', hostClosed: true);
          }
        },
        onHostClosed: (reason) {
          if (gen != _sessionGen || _snap.status == RoomStatus.idle) return;
          _hostOpen = false;
          _fail(
            reason.isNotEmpty ? reason : 'The host closed the room.',
            hostClosed: true,
          );
        },
        onError: ({required String type, String? message}) {
          if (gen != _sessionGen) return;
          if (isRetry) {
            if (_transport == tr) _reconnect(attempt + 1);
            return;
          }
          if (type == 'peer-unavailable') {
            _fail(
              network == ConnectionMode.lan
                  ? 'No LAN room with code $code at $_activeServerEndpoint. Check the code and host IP:port.'
                  : 'No room with code $code. Check the code with the host.',
            );
          } else if (type == 'busy') {
            _fail(
              'A race is running in that room. Try again once it is back in the lobby.',
            );
          } else if (type == 'full') {
            _fail('That room is full. Eight runners is the limit.');
          } else if (_snap.status != RoomStatus.lobby) {
            _fail(
              message ?? 'Could not connect to the host. Check your connection and try again.',
            );
          }
        },
      ),
    );
  }

  /// The app returned to the foreground (after minimize, screen lock or an
  /// interruption). The authoritative match kept running while we were away.
  ///
  /// * Guests re-measure the host clock immediately: a suspended device's
  ///   clock offset is stale and the countdown / race-time sync depends on it.
  ///   If the socket died while backgrounded, its `onClosed` path has already
  ///   (or will momentarily) enter the normal token-based `_reconnect` flow.
  /// * Hosts need nothing: their sockets stayed bound; guests that dropped are
  ///   inside the usual disconnect-grace window and rejoin by token.
  void onAppResumed() {
    if (_disposed || _snap.isHost) return;
    if (_hostOpen && _transport != null && _snap.status != RoomStatus.idle) {
      _syncClock();
    }
  }

  void _syncClock() {
    _pings.clear();
    _pingBurstTimer?.cancel();
    _pingSlowTimer?.cancel();
    var count = 0;

    void send() {
      if (!_hostOpen) return;
      _transport?.sendToHost(
        PingMsg(
          t0: DateTime.now().millisecondsSinceEpoch.toDouble(),
          rtt: _snap.ping?.toDouble(),
        ).toJson(),
      );
    }

    send();
    _pingBurstTimer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      count++;
      send();
      if (count >= 7) {
        _pingBurstTimer?.cancel();
        _pingBurstTimer = null;
        _pingSlowTimer = Timer.periodic(
          const Duration(milliseconds: 2500),
          (_) => send(),
        );
      }
    });
  }

  void _reconnect(int attempt) {
    final gen = _sessionGen;
    _hostOpen = false;
    final old = _transport;
    _transport = null;
    if (old != null) unawaited(old.destroy());
    _retryTimer?.cancel();

    if (attempt >= maxReconnectAttempts) {
      _fail(
        'Lost the connection to the host. Your race could not be rejoined.',
        hostClosed: true,
      );
      return;
    }

    _emit(_snap.copyWith(reconnecting: true));
    _retryTimer = Timer(Duration(milliseconds: attempt == 0 ? 400 : 1500), () {
      if (gen != _sessionGen) return;
      unawaited(
        _connectGuest(
          _snap.code,
          _snap.network,
          gen,
          isRetry: true,
          attempt: attempt,
        ),
      );
      _retryTimer = Timer(const Duration(seconds: 5), () {
        if (gen == _sessionGen && _snap.reconnecting && !_hostOpen) {
          _reconnect(attempt + 1);
        }
      });
    });
  }

  void _onGuestData(NetMsg msg) {
    if (msg is PongMsg) {
      _pings.add(
        PingSample(
          t0: msg.t0,
          host: msg.host,
          t1: DateTime.now().millisecondsSinceEpoch.toDouble(),
        ),
      );
      if (_pings.length > 24) _pings.removeAt(0);
      final est = clockOffset(_pings);
      if (est != null) {
        _clockOffsetMs = est.offset.round();
        final rounded = est.rtt.round();
        final q = qualityForPing(rounded);
        if (_snap.ping == null ||
            (_snap.ping! - rounded).abs() > 4 ||
            _snap.quality != q) {
          _emit(_snap.copyWith(ping: rounded, quality: q));
        }
      }
    } else if (msg is WelcomeMsg) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _emit(_snap.copyWith(selfId: msg.id, reconnecting: false));
      final race = msg.race;
      if (race != null && race.seed != _snap.race?.seed) {
        _incomingSnapshots.clear();
        _incomingGeometry.clear();
        _departed.clear();
        _emit(
          _snap.copyWith(
            race: race,
            settings: race.settings,
            rematch: const <String>[],
            racing: true,
            remoteGenMismatch:
                race.genVersion != null &&
                race.genVersion != GameConstants.genVersion,
          ),
        );
      }
    } else if (msg is RosterMsg) {
      _connectTimer?.cancel();
      _connectTimer = null;
      final normalized = msg.members
          .map(
            (m) => m.copyWith(
              isSelf: m.id == _snap.selfId,
              away: msg.away.contains(m.id),
            ),
          )
          .toList(growable: false);
      _emit(
        _snap.copyWith(
          status: RoomStatus.lobby,
          members: normalized,
          settings: msg.settings,
          rematch: msg.rematch,
          away: msg.away,
          racing: msg.racing,
        ),
      );
    } else if (msg is StartMsg) {
      _incomingSnapshots.clear();
      _incomingGeometry.clear();
      _departed.clear();
      _emit(
        _snap.copyWith(
          race: msg.race,
          settings: msg.race.settings,
          rematch: const <String>[],
          racing: true,
          remoteGenMismatch:
              msg.race.genVersion != null &&
              msg.race.genVersion != GameConstants.genVersion,
        ),
      );
    } else if (msg is GeometryMsg) {
      if (_snap.race != null && msg.seed == _snap.race!.seed) {
        _incomingGeometry.add(msg);
        if (_incomingGeometry.length > _maxQueuedGeometry) {
          _incomingGeometry.removeRange(
            0,
            _incomingGeometry.length - _maxQueuedGeometry,
          );
        }
      }
    } else if (msg is SnapshotMsg) {
      if (_snap.race == null || msg.seed != _snap.race!.seed) return;
      final nowMs = _mono.elapsedMicroseconds / 1000.0;
      _incomingSnapshots.add(QueuedSnapshot(msg: msg, receivedAtMs: nowMs));
      if (_incomingSnapshots.length > _maxQueuedSnapshots) {
        _incomingSnapshots.removeRange(
          0,
          _incomingSnapshots.length - _maxQueuedSnapshots,
        );
      }
    } else if (msg is HostClosedMsg) {
      _fail(
        msg.reason != null && msg.reason!.isNotEmpty
            ? msg.reason!
            : 'The host closed the room.',
        hostClosed: true,
      );
    } else if (msg is LeftMsg) {
      if (msg.id != _snap.selfId) _departed.add(msg.id);
    } else if (msg is FullMsg) {
      _fail('That room is full. Eight runners is the limit.');
    } else if (msg is BusyMsg) {
      _fail(
        'A race is running in that room. Try again once it is back in the lobby.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Both Host & Guest Race Synchronization Helpers
  // ---------------------------------------------------------------------------

  void updateProfile(String name, String charId) {
    final n = cleanPlayerName(name);
    final c = cleanCharacterId(charId);
    _profileName = n;
    _profileCharId = c;
    final updated = _snap.members
        .map((x) => x.id == _snap.selfId ? x.copyWith(name: n, charId: c) : x)
        .toList(growable: false);
    _emit(_snap.copyWith(members: updated));
    if (_snap.isHost && _snap.status == RoomStatus.lobby) {
      _broadcastRoster();
    } else if (_hostOpen) {
      _transport?.sendToHost(ProfileMsg(name: n, charId: c).toJson());
    }
  }

  void setReady(bool ready) {
    if (_snap.isHost || _snap.status != RoomStatus.lobby) return;
    final updated = _snap.members
        .map((x) => x.id == _snap.selfId ? x.copyWith(ready: ready) : x)
        .toList(growable: false);
    _emit(_snap.copyWith(members: updated));
    if (_hostOpen) {
      _transport?.sendToHost(ReadyMsg(ready: ready).toJson());
    }
  }

  void sendInput({
    required int seed,
    required int seq,
    required int tick,
    required InputAction action,
    int? emote,
  }) {
    if (_snap.isHost || !_hostOpen) return;
    _transport?.sendToHost(
      InputMsg(
        seed: seed,
        seq: seq,
        tick: tick,
        action: action,
        emote: action == InputAction.emote ? (emote ?? 0) : null,
      ).toJson(),
    );
  }

  void sendSnapshot(SnapshotMsg msg) {
    if (!_snap.isHost) return;
    _hostTickRef = msg.tick;
    _transport?.broadcast(msg.toJson());
  }

  void sendGeometry(GeometryMsg msg) {
    if (!_snap.isHost) return;
    _transport?.broadcast(msg.toJson());
  }

  List<QueuedGuestInput> takeGuestInputs() {
    if (_incomingInputs.isEmpty) return const <QueuedGuestInput>[];
    final out = List<QueuedGuestInput>.from(_incomingInputs);
    _incomingInputs.clear();
    return out;
  }

  List<QueuedSnapshot> takeSnapshots() {
    if (_incomingSnapshots.isEmpty) return const <QueuedSnapshot>[];
    final out = List<QueuedSnapshot>.from(_incomingSnapshots);
    _incomingSnapshots.clear();
    return out;
  }

  List<GeometryMsg> takeGeometryMessages() {
    if (_incomingGeometry.isEmpty) return const <GeometryMsg>[];
    final out = List<GeometryMsg>.from(_incomingGeometry);
    _incomingGeometry.clear();
    return out;
  }

  void retire() {
    final m = LeftMsg(id: _snap.selfId).toJson();
    if (_snap.isHost) {
      _transport?.broadcast(m);
      markRaceOver();
    } else if (_hostOpen) {
      _transport?.sendToHost(m);
    }
  }

  Future<void> leaveRoom() async {
    final wasHost =
        _snap.isHost && _snap.status != RoomStatus.idle && _transport != null;
    if (wasHost) {
      _transport?.notifyHostClosed('The host closed the room.');
    }
    await _teardown(delayDestroy: wasHost);
    _emit(RoomSnapshot(network: _snap.network, settings: _snap.settings));
  }

  void clearError() {
    _emit(
      _snap.copyWith(
        status: RoomStatus.idle,
        clearError: true,
        clearClosedReason: true,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_teardown());
    super.dispose();
  }
}
