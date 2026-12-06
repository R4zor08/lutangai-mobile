import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'lan_network_info.dart';
import 'native_lan_host.dart';
import 'network_defaults.dart';
import 'udp_discovery.dart';

enum TransportKind {
  nativeHost('native-host'),
  wsRelay('ws-relay');

  const TransportKind(this.wire);
  final String wire;
}

class TransportCallbacks {
  const TransportCallbacks({
    required this.onReady,
    required this.onPeerOpen,
    required this.onPeerClose,
    required this.onData,
    required this.onHostClosed,
    required this.onError,
  });

  final void Function({
    required String selfId,
    required String code,
    String? hostId,
    bool reconnected,
  })
  onReady;

  final void Function(String peerId, bool reconnected) onPeerOpen;
  final void Function(String peerId, bool transient) onPeerClose;
  final void Function(String peerId, Object? data) onData;
  final void Function(String reason) onHostClosed;
  final void Function({required String type, String? message}) onError;
}

abstract interface class RoomTransport {
  TransportKind get kind;
  int? get boundPort;
  bool get usedAlternativePort;
  List<LanAddressInfo> get localAddresses;
  String? get primaryJoinAddress;

  void create(String code, TransportCallbacks cb);
  void join(String code, String token, TransportCallbacks cb);
  bool sendToHost(Object data);
  bool sendToPeer(String peerId, Object data);
  void broadcast(Object data);
  void setRacing(bool racing);
  void closePeer(String peerId);
  void notifyHostClosed([String reason = 'The host closed the room.']);
  void updateDiscoveryInfo({
    required String hostName,
    required String mapId,
    required int playerCount,
    required int maxPlayers,
    required bool racing,
  });
  Future<void> destroy();
}

/// Hosts a local WebSocket room server directly inside the Flutter app
/// (using `dart:io`) plus optional UDP room discovery beacons.
class NativeHostRoomTransport implements RoomTransport {
  NativeHostRoomTransport({
    this.hostConfig = const NativeHostStartConfig(),
    this.enableUdpDiscovery = true,
    this.discoveryPort = NetworkDefaults.defaultDiscoveryPort,
    this.initialHostName = 'Host',
    this.initialMapId = 'the-crossing',
  });

  final NativeHostStartConfig hostConfig;
  final bool enableUdpDiscovery;
  final int discoveryPort;
  final String initialHostName;
  final String initialMapId;

  NativeLanHostServer? _server;
  NativeHostedRoomHandle? _room;
  LanUdpDiscoveryHost? _discoveryHost;
  bool _destroyed = false;

  @override
  TransportKind get kind => TransportKind.nativeHost;

  @override
  int? get boundPort => _server?.boundPort;

  @override
  bool get usedAlternativePort => _server?.usedAlternativePort ?? false;

  @override
  List<LanAddressInfo> get localAddresses =>
      _server?.localAddresses ?? const <LanAddressInfo>[];

  @override
  String? get primaryJoinAddress => _server?.primaryJoinAddress;

  @override
  void create(String code, TransportCallbacks cb) {
    unawaited(_startCreate(code, cb));
  }

  Future<void> _startCreate(String code, TransportCallbacks cb) async {
    try {
      _destroyed = false;
      final server = await NativeLanHostServer.start(hostConfig);
      if (_destroyed) {
        await server.close();
        return;
      }
      _server = server;

      final room = server.openHostedRoom(
        preferredCode: code,
        onPeerOpen: cb.onPeerOpen,
        onPeerClose: cb.onPeerClose,
        onGuestData: cb.onData,
      );
      _room = room;

      if (enableUdpDiscovery && !hostConfig.loopbackOnly) {
        try {
          _discoveryHost = await LanUdpDiscoveryHost.start(
            initialRoom: LanDiscoveredRoom(
              roomCode: room.code,
              hostName: initialHostName,
              hostAddress: server.localAddresses.isNotEmpty
                  ? server.localAddresses.first.address
                  : '127.0.0.1',
              wsPort: server.boundPort,
              mapId: initialMapId,
              playerCount: 1,
              maxPlayers: NetworkDefaults.maxRunners,
              racing: false,
            ),
            discoveryPort: discoveryPort,
          );
        } catch (_) {
          // Discovery is optional — manual IP:port join remains active.
        }
      }

      if (_destroyed) {
        await destroy();
        return;
      }

      cb.onReady(selfId: room.hostId, code: room.code, reconnected: false);
    } catch (e) {
      if (_destroyed) return;
      cb.onError(
        type: 'server-error',
        message: 'Could not start native LAN host server: $e',
      );
    }
  }

  @override
  void join(String code, String token, TransportCallbacks cb) {
    cb.onError(
      type: 'unsupported',
      message: 'NativeHostRoomTransport only creates hosted rooms.',
    );
  }

  @override
  bool sendToHost(Object data) => false;

  @override
  bool sendToPeer(String peerId, Object data) {
    return _room?.sendToGuest(peerId, data) ?? false;
  }

  @override
  void broadcast(Object data) {
    _room?.broadcast(data);
  }

  @override
  void setRacing(bool racing) {
    _room?.setRacing(racing);
  }

  @override
  void closePeer(String peerId) {
    _room?.closeGuest(peerId);
  }

  @override
  void notifyHostClosed([String reason = 'The host closed the room.']) {
    unawaited(_room?.closeRoom(reason: reason));
  }

  @override
  void updateDiscoveryInfo({
    required String hostName,
    required String mapId,
    required int playerCount,
    required int maxPlayers,
    required bool racing,
  }) {
    final room = _room;
    final server = _server;
    final discovery = _discoveryHost;
    if (room == null || server == null || discovery == null) return;
    discovery.updateRoom(
      LanDiscoveredRoom(
        roomCode: room.code,
        hostName: hostName,
        hostAddress: server.localAddresses.isNotEmpty
            ? server.localAddresses.first.address
            : '127.0.0.1',
        wsPort: server.boundPort,
        mapId: mapId,
        playerCount: playerCount,
        maxPlayers: maxPlayers,
        racing: racing,
      ),
    );
  }

  @override
  Future<void> destroy() async {
    _destroyed = true;
    final discovery = _discoveryHost;
    _discoveryHost = null;
    if (discovery != null) {
      await discovery.close();
    }
    final room = _room;
    _room = null;
    if (room != null) {
      await room.closeRoom();
    }
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close();
    }
  }
}

/// WebSocket room relay transport compatible with both `NativeLanHostServer`
/// (`ws://lan-ip:8080/ws`) and the Node.js `/ws` backend (`wss://.../ws`).
class WsRelayRoomTransport implements RoomTransport {
  WsRelayRoomTransport(
    this.wsUrl, {
    this.connectTimeout = const Duration(seconds: 9),
    this.heartbeatInterval = const Duration(seconds: 8),
    this.heartbeatTimeout = const Duration(seconds: 26),
  });

  final String wsUrl;
  final Duration connectTimeout;
  final Duration heartbeatInterval;
  final Duration heartbeatTimeout;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _connectTimer;
  Timer? _heartbeatTimer;
  String _hostId = '';
  bool _isHost = false;
  bool _opened = false;
  bool _destroyed = false;
  DateTime _lastRx = DateTime.now();

  @override
  TransportKind get kind => TransportKind.wsRelay;

  @override
  int? get boundPort => Uri.tryParse(wsUrl)?.port;

  @override
  bool get usedAlternativePort => false;

  @override
  List<LanAddressInfo> get localAddresses => const <LanAddressInfo>[];

  @override
  String? get primaryJoinAddress => null;

  bool _sendRaw(Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null || _destroyed) return false;
    try {
      ch.sink.add(jsonEncode(payload));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void create(String code, TransportCallbacks cb) {
    _openSocket(
      isHost: true,
      initialPayload: <String, dynamic>{'type': 'create', 'code': code},
      cb: cb,
    );
  }

  @override
  void join(String code, String token, TransportCallbacks cb) {
    _openSocket(
      isHost: false,
      initialPayload: <String, dynamic>{
        'type': 'join',
        'code': code,
        'token': token,
      },
      cb: cb,
    );
  }

  void _openSocket({
    required bool isHost,
    required Map<String, dynamic> initialPayload,
    required TransportCallbacks cb,
  }) {
    _destroyed = false;
    _isHost = isHost;
    _opened = false;
    _hostId = '';
    _lastRx = DateTime.now();

    unawaited(_connectAndListen(initialPayload, cb));
  }

  Future<void> _connectAndListen(
    Map<String, dynamic> initialPayload,
    TransportCallbacks cb,
  ) async {
    final Uri uri;
    try {
      uri = Uri.parse(wsUrl);
      if (uri.scheme != 'ws' && uri.scheme != 'wss') {
        throw const FormatException('WebSocket URL must use ws:// or wss://');
      }
    } catch (e) {
      if (!_destroyed) {
        cb.onError(type: 'network', message: 'Invalid WebSocket URL: $e');
      }
      return;
    }

    _connectTimer?.cancel();
    _connectTimer = Timer(connectTimeout, () {
      if (_destroyed || _opened) return;
      _cleanupSocket();
      cb.onError(type: 'timeout', message: 'Timed out connecting to $wsUrl.');
    });

    WebSocketChannel channel;
    try {
      channel = WebSocketChannel.connect(uri);
      _channel = channel;
      await channel.ready.timeout(connectTimeout);
    } catch (e) {
      _connectTimer?.cancel();
      if (_destroyed) return;
      _cleanupSocket();
      cb.onError(
        type: _isHost ? 'server-error' : 'network',
        message: 'Could not reach server at $wsUrl ($e).',
      );
      return;
    }

    if (_destroyed || _channel != channel) {
      try {
        await channel.sink.close();
      } catch (_) {}
      return;
    }

    _lastRx = DateTime.now();
    _sendRaw(initialPayload);
    _startHeartbeat(cb);

    _sub = channel.stream.listen(
      (raw) => _handleMessage(raw, cb),
      onDone: () => _handleDone(cb),
      onError: (Object err) => _handleStreamError(err, cb),
      cancelOnError: false,
    );
  }

  void _startHeartbeat(TransportCallbacks cb) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) {
      if (_destroyed || _channel == null) return;
      if (DateTime.now().difference(_lastRx) > heartbeatTimeout) {
        _cleanupSocket();
        if (_isHost) {
          cb.onError(
            type: 'network',
            message: 'Lost connection to the LUTANGAI server.',
          );
        } else if (_opened && _hostId.isNotEmpty) {
          cb.onPeerClose(_hostId, true);
        } else {
          cb.onError(
            type: 'network',
            message: 'Connection to the host timed out.',
          );
        }
        return;
      }
      _sendRaw(<String, dynamic>{
        'type': 'ws-ping',
        't0': DateTime.now().millisecondsSinceEpoch,
      });
    });
  }

  void _handleMessage(dynamic raw, TransportCallbacks cb) {
    if (_destroyed) return;
    _lastRx = DateTime.now();

    final Object? decoded;
    try {
      final text = raw is String ? raw : utf8.decode(raw as List<int>);
      decoded = jsonDecode(text);
    } catch (_) {
      return;
    }

    if (decoded is! Map || decoded['type'] is! String) return;
    final type = decoded['type'] as String;

    if (type == 'ws-pong') return;

    if (_isHost) {
      if (type == 'room-created' &&
          decoded['selfId'] is String &&
          decoded['code'] is String) {
        _opened = true;
        _connectTimer?.cancel();
        cb.onReady(
          selfId: decoded['selfId'] as String,
          code: decoded['code'] as String,
          reconnected: false,
        );
      } else if (type == 'peer-open' && decoded['id'] is String) {
        cb.onPeerOpen(decoded['id'] as String, decoded['reconnected'] == true);
      } else if (type == 'peer-close' && decoded['id'] is String) {
        cb.onPeerClose(decoded['id'] as String, decoded['transient'] == true);
      } else if (type == 'relay' && decoded['from'] is String) {
        cb.onData(decoded['from'] as String, decoded['data']);
      } else if (type == 'ws-error') {
        _connectTimer?.cancel();
        cb.onError(
          type: decoded['reason'] is String
              ? decoded['reason'] as String
              : 'ws-error',
          message: decoded['message'] is String
              ? decoded['message'] as String
              : null,
        );
      }
      return;
    }

    if (type == 'joined' &&
        decoded['selfId'] is String &&
        decoded['hostId'] is String &&
        decoded['code'] is String) {
      _opened = true;
      _connectTimer?.cancel();
      _hostId = decoded['hostId'] as String;
      final reconnected = decoded['reconnected'] == true;
      cb.onReady(
        selfId: decoded['selfId'] as String,
        code: decoded['code'] as String,
        hostId: _hostId,
        reconnected: reconnected,
      );
      cb.onPeerOpen(_hostId, reconnected);
    } else if (type == 'relay' && decoded['from'] is String) {
      cb.onData(decoded['from'] as String, decoded['data']);
    } else if (type == 'host-closed') {
      final reason = decoded['reason'] is String
          ? decoded['reason'] as String
          : 'The host closed the room.';
      _destroyed = true;
      _cleanupSocket();
      cb.onHostClosed(reason);
    } else if (type == 'ws-error') {
      _connectTimer?.cancel();
      final reason = decoded['reason'] is String
          ? decoded['reason'] as String
          : 'ws-error';
      final mapped = reason == 'not-found' ? 'peer-unavailable' : reason;
      cb.onError(
        type: mapped,
        message: decoded['message'] is String
            ? decoded['message'] as String
            : null,
      );
    }
  }

  void _handleDone(TransportCallbacks cb) {
    if (_destroyed) return;
    _cleanupSocket();
    if (_isHost) {
      cb.onError(
        type: 'network',
        message: 'Lost connection to the LUTANGAI server.',
      );
    } else if (_opened && _hostId.isNotEmpty) {
      cb.onPeerClose(_hostId, true);
    } else {
      cb.onError(
        type: 'network',
        message: 'Could not reach the LUTANGAI WebSocket server.',
      );
    }
  }

  void _handleStreamError(Object err, TransportCallbacks cb) {
    if (_destroyed) return;
    _cleanupSocket();
    if (!_opened) {
      cb.onError(
        type: _isHost ? 'server-error' : 'network',
        message: 'Could not reach the LUTANGAI WebSocket server ($err).',
      );
    } else if (!_isHost && _hostId.isNotEmpty) {
      cb.onPeerClose(_hostId, true);
    } else {
      cb.onError(type: 'network', message: 'Connection error: $err');
    }
  }

  @override
  bool sendToHost(Object data) {
    if (_isHost) return false;
    return _sendRaw(<String, dynamic>{'type': 'relay', 'data': data});
  }

  @override
  bool sendToPeer(String peerId, Object data) {
    if (!_isHost) return false;
    return _sendRaw(<String, dynamic>{
      'type': 'relay',
      'to': peerId,
      'data': data,
    });
  }

  @override
  void broadcast(Object data) {
    if (!_isHost) return;
    _sendRaw(<String, dynamic>{'type': 'relay', 'data': data});
  }

  @override
  void setRacing(bool racing) {
    if (!_isHost) return;
    _sendRaw(<String, dynamic>{'type': 'room-state', 'racing': racing});
  }

  @override
  void closePeer(String peerId) {
    // Relay server manages individual guest sockets.
  }

  @override
  void notifyHostClosed([String reason = 'The host closed the room.']) {
    if (!_isHost) return;
    _sendRaw(<String, dynamic>{'type': 'host-close', 'reason': reason});
  }

  @override
  void updateDiscoveryInfo({
    required String hostName,
    required String mapId,
    required int playerCount,
    required int maxPlayers,
    required bool racing,
  }) {}

  void _cleanupSocket() {
    _connectTimer?.cancel();
    _connectTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    unawaited(_sub?.cancel());
    _sub = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        unawaited(ch.sink.close());
      } catch (_) {}
    }
  }

  @override
  Future<void> destroy() async {
    _destroyed = true;
    _cleanupSocket();
  }
}
