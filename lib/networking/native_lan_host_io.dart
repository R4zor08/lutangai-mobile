import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'lan_network_info.dart';
import 'native_lan_host.dart';
import 'network_defaults.dart';
import 'protocol.dart';

bool isNativeLanHostSupported() => true;

Future<NativeLanHostServer> startNativeLanHostServer([
  NativeHostStartConfig config = const NativeHostStartConfig(),
]) => _IoNativeLanHostServer.bind(config);

class _RelayClientMeta {
  _RelayClientMeta(this.socket);

  final WebSocket socket;
  String? id;
  String? roomCode;
  bool isHost = false;
  String token = '';
}

class _GuestSlot {
  _GuestSlot({required this.id, required this.token, this.socket});

  final String id;
  final String token;
  WebSocket? socket;
}

class _RelayRoom {
  _RelayRoom({
    required this.code,
    required this.hostId,
    this.hostSocket,
    this.onPeerOpen,
    this.onPeerClose,
    this.onGuestData,
  }) : createdAt = DateTime.now(),
       lastActiveAt = DateTime.now();

  final String code;
  final String hostId;
  WebSocket? hostSocket;
  void Function(String peerId, bool reconnected)? onPeerOpen;
  void Function(String peerId, bool transient)? onPeerClose;
  void Function(String peerId, Object? data)? onGuestData;

  final Map<String, _GuestSlot> guests = <String, _GuestSlot>{};
  final Map<String, String> tokens = <String, String>{};
  final Map<String, Timer> graceTimers = <String, Timer>{};

  bool racing = false;
  final DateTime createdAt;
  DateTime lastActiveAt;
}

class _IoHostedRoomHandle implements NativeHostedRoomHandle {
  _IoHostedRoomHandle(this._server, this._room);

  final _IoNativeLanHostServer _server;
  final _RelayRoom _room;
  bool _closed = false;

  @override
  String get code => _room.code;

  @override
  String get hostId => _room.hostId;

  @override
  bool sendToGuest(String guestId, Object data) {
    if (_closed) return false;
    final guest = _room.guests[guestId];
    if (guest?.socket == null) return false;
    _room.lastActiveAt = DateTime.now();
    return _server._sendJson(guest!.socket, <String, dynamic>{
      'type': 'relay',
      'from': _room.hostId,
      'data': data,
    });
  }

  @override
  void broadcast(Object data) {
    if (_closed) return;
    _room.lastActiveAt = DateTime.now();
    if (data is Map) {
      if (data['type'] == 'start') {
        _room.racing = true;
      } else if (data['type'] == 'roster' && data['racing'] is bool) {
        _room.racing = data['racing'] as bool;
      }
    }
    final envelope = <String, dynamic>{
      'type': 'relay',
      'from': _room.hostId,
      'data': data,
    };
    final encoded = jsonEncode(envelope);
    for (final guest in _room.guests.values) {
      final sock = guest.socket;
      if (sock != null && sock.readyState == WebSocket.open) {
        try {
          sock.add(encoded);
        } catch (_) {}
      }
    }
  }

  @override
  void closeGuest(String guestId) {
    final slot = _room.guests.remove(guestId);
    if (slot == null) return;
    if (slot.token.isNotEmpty) _room.tokens.remove(slot.token);
    _room.graceTimers.remove(guestId)?.cancel();
    final sock = slot.socket;
    if (sock != null) {
      final meta = _server._clients[sock];
      if (meta != null) meta.roomCode = null;
      try {
        sock.close(WebSocketStatus.normalClosure, 'Removed by host');
      } catch (_) {}
    }
  }

  @override
  void setRacing(bool racing) {
    _room.racing = racing;
    _room.lastActiveAt = DateTime.now();
  }

  @override
  Future<void> closeRoom({String reason = 'The host closed the room.'}) async {
    if (_closed) return;
    _closed = true;
    await _server._closeRoom(_room.code, reason: reason);
  }
}

class _IoNativeLanHostServer implements NativeLanHostServer {
  _IoNativeLanHostServer._(
    this._server, {
    required this.requestedPort,
    required this.usedAlternativePort,
    required this.wsPath,
    required this.idleRoomTimeout,
    required List<LanAddressInfo> initialAddresses,
  }) : _addresses = initialAddresses {
    _server.listen(_handleHttpRequest, onError: (_) {});
    _reapTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _reapIdleRooms(),
    );
  }

  static const Duration _graceTimeout = Duration(seconds: 25);

  final HttpServer _server;
  @override
  final int requestedPort;
  @override
  final bool usedAlternativePort;
  @override
  final String wsPath;
  final Duration idleRoomTimeout;

  final Random _rng = Random.secure();
  final Map<String, _RelayRoom> _rooms = <String, _RelayRoom>{};
  final Map<WebSocket, _RelayClientMeta> _clients =
      <WebSocket, _RelayClientMeta>{};
  List<LanAddressInfo> _addresses;
  Timer? _reapTimer;
  bool _closed = false;

  static Future<_IoNativeLanHostServer> bind(
    NativeHostStartConfig config,
  ) async {
    final bindAddr = config.loopbackOnly
        ? InternetAddress.loopbackIPv4
        : InternetAddress.anyIPv4;
    final cleanWsPath = config.wsPath.startsWith('/')
        ? config.wsPath
        : '/${config.wsPath}';

    final candidates = <int>[config.port];
    if (config.allowAlternativePort && config.port != 0) {
      for (final alt in NetworkDefaults.alternativeLanPorts) {
        if (!candidates.contains(alt)) candidates.add(alt);
      }
      candidates.add(0); // Ephemeral fallback as last resort
    }

    HttpServer? bound;
    SocketException? lastError;
    for (final candidate in candidates) {
      try {
        bound = await HttpServer.bind(bindAddr, candidate, shared: false);
        break;
      } on SocketException catch (e) {
        lastError = e;
      }
    }

    if (bound == null) {
      throw lastError ??
          SocketException(
            'Could not bind local WebSocket server on port ${config.port}.',
          );
    }

    final addresses = await LanNetworkInfo.detectLocalIpv4Addresses();
    return _IoNativeLanHostServer._(
      bound,
      requestedPort: config.port,
      usedAlternativePort: config.port != 0 && bound.port != config.port,
      wsPath: cleanWsPath,
      idleRoomTimeout: config.idleRoomTimeout,
      initialAddresses: addresses,
    );
  }

  @override
  int get boundPort => _server.port;

  @override
  bool get isRunning => !_closed;

  @override
  List<LanAddressInfo> get localAddresses =>
      List<LanAddressInfo>.unmodifiable(_addresses);

  @override
  int get activeClientCount => _clients.length;

  @override
  int get activeRoomCount => _rooms.length;

  @override
  String? get primaryJoinAddress {
    if (_addresses.isEmpty) return null;
    return _addresses.first.addressWithPort(boundPort);
  }

  @override
  Future<List<LanAddressInfo>> refreshAddresses() async {
    _addresses = await LanNetworkInfo.detectLocalIpv4Addresses();
    return localAddresses;
  }

  String _makeRoomCode() {
    for (var attempt = 0; attempt < 32; attempt++) {
      final buf = StringBuffer();
      for (var i = 0; i < 5; i++) {
        buf.write(roomCodeAlphabet[_rng.nextInt(roomCodeAlphabet.length)]);
      }
      final code = buf.toString();
      if (!_rooms.containsKey(code)) return code;
    }
    throw StateError('Could not allocate unique room code.');
  }

  String _makePeerId() {
    final hex = List<String>.generate(
      4,
      (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return 'ws-$hex';
  }

  @override
  NativeHostedRoomHandle openHostedRoom({
    String? preferredCode,
    required void Function(String peerId, bool reconnected) onPeerOpen,
    required void Function(String peerId, bool transient) onPeerClose,
    required void Function(String peerId, Object? data) onGuestData,
  }) {
    if (_closed) {
      throw StateError('Native LAN host server is closed.');
    }
    final normalized = normalizeRoomCode(preferredCode ?? '');
    final code = normalized.length == 5 && !_rooms.containsKey(normalized)
        ? normalized
        : _makeRoomCode();
    final hostId = _makePeerId();
    final room = _RelayRoom(
      code: code,
      hostId: hostId,
      onPeerOpen: onPeerOpen,
      onPeerClose: onPeerClose,
      onGuestData: onGuestData,
    );
    _rooms[code] = room;
    return _IoHostedRoomHandle(this, room);
  }

  Future<void> _handleHttpRequest(HttpRequest req) async {
    try {
      if (WebSocketTransformer.isUpgradeRequest(req)) {
        final path = req.uri.path;
        if (path == wsPath || path == '$wsPath/' || path == '/') {
          final ws = await WebSocketTransformer.upgrade(req);
          _attachSocket(ws);
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }

      req.response.headers.set('Access-Control-Allow-Origin', '*');
      req.response.headers.set('Cache-Control', 'no-store');

      if (req.uri.path == NetworkDefaults.healthEndpoint) {
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, dynamic>{
            'ok': true,
            'name': 'lutangai-native-host',
            'protocolVersion': protocolVersion,
            'wsPath': wsPath,
            'port': boundPort,
            'wsClients': _clients.length,
            'rooms': _rooms.length,
            'roomCodes': _rooms.keys.toList(growable: false),
            'lanAddresses': _addresses
                .map(
                  (a) => <String, dynamic>{
                    'name': a.interfaceName,
                    'address': a.address,
                    'isPrivate': a.isPrivate,
                    'transport': a.transportLabel,
                  },
                )
                .toList(growable: false),
            'https': false,
          }),
        );
        await req.response.close();
        return;
      }

      if (req.uri.path == '/') {
        req.response.headers.contentType = ContentType.html;
        final ips = _addresses.isEmpty
            ? 'No Wi-Fi/hotspot IPv4 detected'
            : _addresses.map((a) => '${a.address}:$boundPort').join(', ');
        final codes = _rooms.isEmpty ? 'None active' : _rooms.keys.join(', ');
        req.response.write(
          '<!doctype html><html><head><meta charset="utf-8"><title>LUTANGAI LAN Host</title></head>'
          '<body style="background:#11151B;color:#F2F5FA;font-family:monospace;padding:24px;">'
          '<h1 style="color:#FFC928;">LUTANGAI Native LAN Host</h1>'
          '<p>WebSocket Relay: <b>ws://$ips$wsPath</b></p>'
          '<p>Active Room Code(s): <b>$codes</b></p>'
          '<p>Open LUTANGAI on your phone or computer, pick <b>Multiplayer &rarr; LAN</b>, and enter this IP, port <b>$boundPort</b>, and room code.</p>'
          '</body></html>',
        );
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    } catch (_) {
      try {
        await req.response.close();
      } catch (_) {}
    }
  }

  void _attachSocket(WebSocket ws) {
    ws.pingInterval = const Duration(seconds: 10);
    final meta = _RelayClientMeta(ws);
    _clients[ws] = meta;
    ws.listen(
      (raw) => _handleWsMessage(ws, raw),
      onDone: () => _detachClient(ws),
      onError: (_) => _detachClient(ws),
      cancelOnError: false,
    );
  }

  bool _sendJson(WebSocket? ws, Map<String, dynamic> payload) {
    if (ws == null || ws.readyState != WebSocket.open) return false;
    try {
      ws.add(jsonEncode(payload));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _handleWsMessage(WebSocket ws, dynamic raw) {
    final meta = _clients[ws];
    if (meta == null) return;

    final int byteLen;
    if (raw is String) {
      byteLen = utf8.encode(raw).length;
    } else if (raw is List<int>) {
      byteLen = raw.length;
    } else {
      return;
    }

    if (byteLen > NetworkDefaults.maxWsPayloadBytes) {
      _sendJson(ws, <String, dynamic>{
        'type': 'ws-error',
        'reason': 'payload-too-large',
        'message': 'Message exceeded size limit.',
      });
      try {
        ws.close(1009, 'Message too big');
      } catch (_) {}
      return;
    }

    final Object? decoded;
    try {
      final text = raw is String ? raw : utf8.decode(raw as List<int>);
      decoded = jsonDecode(text);
    } catch (_) {
      _sendJson(ws, <String, dynamic>{
        'type': 'ws-error',
        'reason': 'bad-json',
        'message': 'Invalid JSON payload.',
      });
      return;
    }

    if (decoded is! Map || decoded['type'] is! String) return;
    final type = decoded['type'] as String;

    if (type == 'ws-ping') {
      _sendJson(ws, <String, dynamic>{
        'type': 'ws-pong',
        't0': decoded['t0'] is num
            ? decoded['t0']
            : DateTime.now().millisecondsSinceEpoch,
      });
      return;
    }

    if (type == 'create') {
      if (meta.roomCode != null) _detachKeepSocket(ws, meta);
      final reqCode = normalizeRoomCode('${decoded['code'] ?? ''}');
      final code = reqCode.length == 5 && !_rooms.containsKey(reqCode)
          ? reqCode
          : _makeRoomCode();
      final selfId = _makePeerId();
      final room = _RelayRoom(code: code, hostId: selfId, hostSocket: ws);
      _rooms[code] = room;
      meta.id = selfId;
      meta.roomCode = code;
      meta.isHost = true;
      meta.token = '';
      _sendJson(ws, <String, dynamic>{
        'type': 'room-created',
        'code': code,
        'selfId': selfId,
      });
      return;
    }

    if (type == 'join') {
      if (meta.roomCode != null) _detachKeepSocket(ws, meta);
      final code = normalizeRoomCode('${decoded['code'] ?? ''}');
      final room = _rooms[code];
      final hostAlive =
          room != null &&
          (room.onGuestData != null ||
              (room.hostSocket != null &&
                  room.hostSocket!.readyState == WebSocket.open));
      if (!hostAlive) {
        _sendJson(ws, <String, dynamic>{
          'type': 'ws-error',
          'reason': 'not-found',
          'code': code,
          'message': 'No room with code $code.',
        });
        return;
      }

      room.lastActiveAt = DateTime.now();
      final token =
          decoded['token'] is String &&
              (decoded['token'] as String).length <= 80
          ? decoded['token'] as String
          : '';
      final prevId = token.isNotEmpty ? room.tokens[token] : null;

      if (prevId != null && room.guests.containsKey(prevId)) {
        room.graceTimers.remove(prevId)?.cancel();
        final existing = room.guests[prevId];
        final oldWs = existing?.socket;
        if (oldWs != null && oldWs != ws) {
          final oldMeta = _clients[oldWs];
          if (oldMeta != null) oldMeta.roomCode = null;
          try {
            oldWs.close(WebSocketStatus.normalClosure, 'Replaced by reconnect');
          } catch (_) {}
        }
        room.guests[prevId] = _GuestSlot(id: prevId, token: token, socket: ws);
        meta.id = prevId;
        meta.roomCode = code;
        meta.isHost = false;
        meta.token = token;
        _sendJson(ws, <String, dynamic>{
          'type': 'joined',
          'code': code,
          'selfId': prevId,
          'hostId': room.hostId,
          'reconnected': true,
        });
        _notifyHostPeerOpen(room, prevId, reconnected: true);
        return;
      }

      if (room.racing) {
        _sendJson(ws, <String, dynamic>{
          'type': 'ws-error',
          'reason': 'busy',
          'code': code,
          'message': 'A race is running in that room.',
        });
        return;
      }

      if (room.guests.length + 1 >= NetworkDefaults.maxRunners) {
        _sendJson(ws, <String, dynamic>{
          'type': 'ws-error',
          'reason': 'full',
          'code': code,
          'message': 'That room is full.',
        });
        return;
      }

      final selfId = _makePeerId();
      room.guests[selfId] = _GuestSlot(id: selfId, token: token, socket: ws);
      if (token.isNotEmpty) room.tokens[token] = selfId;
      meta.id = selfId;
      meta.roomCode = code;
      meta.isHost = false;
      meta.token = token;
      _sendJson(ws, <String, dynamic>{
        'type': 'joined',
        'code': code,
        'selfId': selfId,
        'hostId': room.hostId,
        'reconnected': false,
      });
      _notifyHostPeerOpen(room, selfId, reconnected: false);
      return;
    }

    if (type == 'host-close') {
      if (!meta.isHost || meta.roomCode == null) return;
      final reason = decoded['reason'] is String
          ? decoded['reason'] as String
          : 'The host closed the room.';
      unawaited(_closeRoom(meta.roomCode!, reason: reason));
      return;
    }

    if (type == 'room-state') {
      if (!meta.isHost || meta.roomCode == null) return;
      final room = _rooms[meta.roomCode!];
      if (room == null) return;
      room.lastActiveAt = DateTime.now();
      room.racing = decoded['racing'] == true;
      return;
    }

    if (type == 'relay') {
      if (meta.roomCode == null) return;
      final data = decoded['data'];
      if (data is! Map || data['type'] is! String) return;
      final room = _rooms[meta.roomCode!];
      if (room == null) return;
      room.lastActiveAt = DateTime.now();

      if (meta.isHost) {
        if (data['type'] == 'start') {
          room.racing = true;
        } else if (data['type'] == 'roster' && data['racing'] is bool) {
          room.racing = data['racing'] as bool;
        }
        final envelope = <String, dynamic>{
          'type': 'relay',
          'from': room.hostId,
          'data': data,
        };
        final to = decoded['to'];
        if (to is String) {
          final target = room.guests[to];
          if (target?.socket != null) {
            _sendJson(target!.socket, envelope);
          }
        } else {
          final encoded = jsonEncode(envelope);
          for (final guest in room.guests.values) {
            final sock = guest.socket;
            if (sock != null && sock.readyState == WebSocket.open) {
              try {
                sock.add(encoded);
              } catch (_) {}
            }
          }
        }
        return;
      }

      // Guest -> host: server stamps `from`
      final guestId = meta.id;
      if (guestId == null) return;
      if (room.onGuestData != null) {
        room.onGuestData!.call(guestId, data);
      } else if (room.hostSocket != null) {
        _sendJson(room.hostSocket, <String, dynamic>{
          'type': 'relay',
          'from': guestId,
          'data': data,
        });
      }
    }
  }

  void _notifyHostPeerOpen(
    _RelayRoom room,
    String peerId, {
    required bool reconnected,
  }) {
    if (room.onPeerOpen != null) {
      room.onPeerOpen!.call(peerId, reconnected);
    } else if (room.hostSocket != null) {
      _sendJson(room.hostSocket, <String, dynamic>{
        'type': 'peer-open',
        'id': peerId,
        'reconnected': reconnected,
      });
    }
  }

  void _notifyHostPeerClose(
    _RelayRoom room,
    String peerId, {
    required bool transient,
  }) {
    if (room.onPeerClose != null) {
      room.onPeerClose!.call(peerId, transient);
    } else if (room.hostSocket != null) {
      _sendJson(room.hostSocket, <String, dynamic>{
        'type': 'peer-close',
        'id': peerId,
        'transient': transient,
      });
    }
  }

  void _detachKeepSocket(WebSocket ws, _RelayClientMeta meta) {
    final code = meta.roomCode;
    if (code == null) return;
    final room = _rooms[code];
    if (room == null) {
      meta.roomCode = null;
      return;
    }
    if (meta.isHost && room.hostSocket == ws) {
      unawaited(_closeRoom(code, reason: 'The host left the room.'));
    } else if (meta.id != null) {
      final id = meta.id!;
      room.guests.remove(id);
      if (meta.token.isNotEmpty) room.tokens.remove(meta.token);
      _notifyHostPeerClose(room, id, transient: false);
      meta.roomCode = null;
    }
  }

  void _detachClient(WebSocket ws) {
    final meta = _clients.remove(ws);
    if (meta == null || meta.roomCode == null) return;
    final room = _rooms[meta.roomCode!];
    if (room == null) return;

    if (meta.isHost && room.hostSocket == ws) {
      unawaited(_closeRoom(room.code, reason: 'The host disconnected.'));
      return;
    }

    final id = meta.id;
    if (id == null) return;
    final entry = room.guests[id];
    if (entry == null || entry.socket != ws) return;
    entry.socket = null;

    if (room.racing && meta.token.isNotEmpty) {
      _notifyHostPeerClose(room, id, transient: true);
      room.graceTimers.remove(id)?.cancel();
      room.graceTimers[id] = Timer(_graceTimeout, () {
        room.graceTimers.remove(id);
        final cur = room.guests[id];
        if (cur != null && cur.socket == null) {
          room.guests.remove(id);
          if (cur.token.isNotEmpty) room.tokens.remove(cur.token);
          _notifyHostPeerClose(room, id, transient: false);
        }
      });
      return;
    }

    room.guests.remove(id);
    if (meta.token.isNotEmpty) room.tokens.remove(meta.token);
    _notifyHostPeerClose(room, id, transient: false);
  }

  Future<void> _closeRoom(
    String code, {
    String reason = 'The host closed the room.',
  }) async {
    final room = _rooms.remove(code);
    if (room == null) return;
    for (final timer in room.graceTimers.values) {
      timer.cancel();
    }
    room.graceTimers.clear();
    for (final guest in room.guests.values) {
      final sock = guest.socket;
      if (sock != null) {
        _sendJson(sock, <String, dynamic>{
          'type': 'host-closed',
          'reason': reason,
        });
        final meta = _clients[sock];
        if (meta != null) meta.roomCode = null;
        try {
          await sock.close(WebSocketStatus.normalClosure, 'Room closed');
        } catch (_) {}
      }
    }
    room.guests.clear();
    room.tokens.clear();
    if (room.hostSocket != null) {
      final hmeta = _clients[room.hostSocket!];
      if (hmeta != null) hmeta.roomCode = null;
    }
  }

  void _reapIdleRooms() {
    if (_closed) return;
    final now = DateTime.now();
    final stale = <String>[];
    for (final entry in _rooms.entries) {
      if (now.difference(entry.value.lastActiveAt) > idleRoomTimeout) {
        stale.add(entry.key);
      }
    }
    for (final code in stale) {
      unawaited(_closeRoom(code, reason: 'Room closed due to inactivity.'));
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _reapTimer?.cancel();
    _reapTimer = null;
    for (final code in _rooms.keys.toList(growable: false)) {
      await _closeRoom(code, reason: 'The host closed the room.');
    }
    for (final ws in _clients.keys.toList(growable: false)) {
      try {
        await ws.close(WebSocketStatus.goingAway, 'Server shutting down');
      } catch (_) {}
    }
    _clients.clear();
    await _server.close(force: true);
  }
}
