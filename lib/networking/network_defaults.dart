import 'package:flutter/foundation.dart' show kIsWeb;

import '../models/enums.dart';
import '../models/race_ui_models.dart';

/// Parsed query parameters for deep-link / Web invite URLs (e.g. `?room=ABCDE`).
class InviteLaunchParams {
  const InviteLaunchParams({
    required this.roomCode,
    this.connectionMode,
    this.serverSignal,
    this.secure,
  });

  final String roomCode;
  final ConnectionMode? connectionMode;
  final String? serverSignal;
  final bool? secure;
}

/// Multiplayer networking, native LAN host, and Protocol v3 defaults.
abstract final class NetworkDefaults {
  static const int protocolVersion = 3;

  /// Optional compile-time online relay server (`--dart-define=LUTANGAI_ONLINE_URL=...`).
  /// Empty by default so offline/LAN operation never depends on online config.
  static const String compileTimeOnlineServer = String.fromEnvironment(
    'LUTANGAI_ONLINE_URL',
  );

  /// Default port for the existing Node.js multiplayer relay server (`npm run server`).
  static const int defaultLanPort = 9000;

  /// Default port for the Phase 5B.6 native Dart `dart:io` LAN WebSocket host.
  static const int defaultNativeLanPort = 8080;

  /// Default UDP broadcast discovery port for optional LAN room scanning.
  static const int defaultDiscoveryPort = 41234;

  /// Alternative ports tried automatically when the requested native host port is busy.
  static const List<int> alternativeLanPorts = <int>[
    8080,
    8081,
    8082,
    8083,
    9000,
  ];

  static const int maxRunners = 8;
  static const int roomCodeLength = 5;
  static const int maxWsPayloadBytes = 65536;

  static const String wsPath = '/ws';
  static const String peerPath = '/peerjs';
  static const String healthEndpoint = '/health';
  static const String iceEndpoint = '/api/ice';

  static const List<String> defaultStunServers = <String>[
    'stun:stun.l.google.com:19302',
    'stun:stun1.l.google.com:19302',
    'stun:global.stun.twilio.com:3478',
  ];

  static bool isValidPort(int? port) =>
      port != null && port >= 1 && port <= 65535;

  static int normalizePort(int? port, {int fallback = defaultNativeLanPort}) =>
      isValidPort(port) ? port! : fallback;

  static bool isLoopbackHost(String host) {
    final h = host.trim().toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
    return h == 'localhost' || h == '::1' || h.startsWith('127.');
  }

  static bool isLinkLocalIp(String host) {
    final h = host.trim().toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
    return h.startsWith('169.254.') || h.startsWith('fe80:');
  }

  static bool isPrivateIp(String host) {
    final h = host.trim().toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
    if (h.isEmpty) return false;
    if (h == 'localhost' || h == '::1' || h.endsWith('.local')) return true;
    if (h.startsWith('fe80:') || h.startsWith('169.254.')) return true;
    if (h.startsWith('127.') ||
        h.startsWith('10.') ||
        h.startsWith('192.168.')) {
      return true;
    }
    final match = RegExp(r'^172\.(\d+)\.').firstMatch(h);
    if (match != null) {
      final second = int.tryParse(match.group(1)!) ?? -1;
      return second >= 16 && second <= 31;
    }
    return false;
  }

  static bool isReachableLanIpv4(String ip) {
    final clean = ip.trim();
    if (!RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(clean)) return false;
    if (clean.startsWith('127.') || clean.startsWith('169.254.')) return false;
    if (clean == '0.0.0.0') return false;
    return true;
  }

  static String stripSchemeAndTrailingSlash(String raw) {
    var clean = raw.trim();
    clean = clean.replaceFirst(
      RegExp(r'^(wss?|https?)://', caseSensitive: false),
      '',
    );
    // Drop path suffix if someone pasted `http://192.168.1.5:8080/ws`
    final slashIdx = clean.indexOf('/');
    if (slashIdx >= 0) {
      clean = clean.substring(0, slashIdx);
    }
    return clean.replaceFirst(RegExp(r'/+$'), '');
  }

  static ({String host, int? port}) splitHostAndPort(String raw) {
    final clean = stripSchemeAndTrailingSlash(raw);
    if (clean.isEmpty) return (host: '', port: null);
    final v6 = RegExp(r'^(\[[^\]]+\])(?::(\d+))?$').firstMatch(clean);
    if (v6 != null) {
      return (
        host: v6.group(1)!,
        port: v6.group(2) != null ? int.tryParse(v6.group(2)!) : null,
      );
    }
    final colon = clean.lastIndexOf(':');
    if (colon > 0 && clean.indexOf(':') == colon) {
      final portStr = clean.substring(colon + 1);
      final parsedPort = int.tryParse(portStr);
      if (parsedPort != null) {
        return (host: clean.substring(0, colon), port: parsedPort);
      }
    }
    return (host: clean, port: null);
  }

  /// Appends [defaultPort] (`9000` by default for Node.js relay parity) to bare private IPs.
  static String withLanPort(String raw, {int defaultPort = defaultLanPort}) {
    final clean = stripSchemeAndTrailingSlash(raw);
    if (clean.isEmpty) return '';
    final parsed = splitHostAndPort(clean);
    if (parsed.port != null) return '${parsed.host}:${parsed.port}';
    return isPrivateIp(parsed.host)
        ? '${parsed.host}:$defaultPort'
        : parsed.host;
  }

  /// Appends [defaultPort] (`8080` by default for Native Dart LAN host) to bare private IPs.
  static String withNativeLanPort(
    String raw, {
    int defaultPort = defaultNativeLanPort,
  }) => withLanPort(raw, defaultPort: defaultPort);

  /// Online non-private hosts must always use TLS (`wss://` / `https://`).
  static bool requiresTlsForOnline(String hostOrUrl) {
    final host = splitHostAndPort(hostOrUrl).host;
    if (host.isEmpty) return true;
    return !isPrivateIp(host);
  }

  static String serverWsUrl(
    String signal, {
    bool secure = false,
    bool requireTls = false,
    String path = wsPath,
    int defaultPort = defaultLanPort,
  }) {
    final trimmed = signal.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    final explicitTls =
        lower.startsWith('wss://') || lower.startsWith('https://');
    final explicitCleartext =
        lower.startsWith('ws://') || lower.startsWith('http://');
    if (requireTls && explicitCleartext) return '';
    final clean = withLanPort(trimmed, defaultPort: defaultPort);
    if (clean.isEmpty) return '';
    final host = splitHostAndPort(clean).host;
    if (host.isEmpty) return '';
    final useTls =
        requireTls || explicitTls || secure || requiresTlsForOnline(host);
    final scheme = useTls ? 'wss' : 'ws';
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return '$scheme://$clean$normalizedPath';
  }

  static String serverHttpUrl(
    String signal, {
    bool secure = false,
    bool requireTls = false,
    String path = healthEndpoint,
    int defaultPort = defaultLanPort,
  }) {
    final trimmed = signal.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    final explicitTls =
        lower.startsWith('wss://') || lower.startsWith('https://');
    final explicitCleartext =
        lower.startsWith('ws://') || lower.startsWith('http://');
    if (requireTls && explicitCleartext) return '';
    final clean = withLanPort(trimmed, defaultPort: defaultPort);
    if (clean.isEmpty) return '';
    final host = splitHostAndPort(clean).host;
    if (host.isEmpty) return '';
    final useTls =
        requireTls || explicitTls || secure || requiresTlsForOnline(host);
    final scheme = useTls ? 'https' : 'http';
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return '$scheme://$clean$normalizedPath';
  }

  /// Resolves an initial [ServerConfigModel] when none is saved locally.
  ///
  /// - Uses `--dart-define=LUTANGAI_ONLINE_URL=...` if provided at build time.
  /// - On Web (`https://` production hosting), auto-defaults to the current
  ///   origin so same-origin `/ws` relay works without manual setup.
  /// - Otherwise returns an empty config so offline/LAN never depends on cloud.
  static ServerConfigModel defaultOnlineServerConfig({
    bool isWeb = kIsWeb,
    Uri? baseUri,
    String compileTimeUrl = compileTimeOnlineServer,
  }) {
    final defined = compileTimeUrl.trim();
    if (defined.isNotEmpty) {
      final host = splitHostAndPort(defined).host;
      final lower = defined.toLowerCase();
      final explicitTls =
          lower.startsWith('https://') || lower.startsWith('wss://');
      final isPrivate = host.isNotEmpty && isPrivateIp(host);
      return ServerConfigModel(
        signal: defined,
        secure: explicitTls || !isPrivate,
      );
    }

    if (isWeb && baseUri != null) {
      final scheme = baseUri.scheme.toLowerCase();
      if (scheme == 'https' && baseUri.host.isNotEmpty) {
        final signal = baseUri.hasPort && baseUri.port != 443
            ? '${baseUri.host}:${baseUri.port}'
            : baseUri.host;
        return ServerConfigModel(signal: signal, secure: true);
      }
    }

    return const ServerConfigModel();
  }

  /// Builds a shareable Web invite link carrying the room code and endpoint.
  static String buildWebInviteUrl(
    Uri baseUri, {
    required String roomCode,
    required bool isOnline,
    String? hostAddress,
    String? serverSignal,
  }) {
    final normalizedCode = roomCode.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    final params = <String, String>{
      if (normalizedCode.isNotEmpty) 'room': normalizedCode,
      'net': isOnline ? 'online' : 'lan',
    };
    if (isOnline) {
      final s = (serverSignal ?? '').trim();
      if (s.isNotEmpty) params['server'] = s;
    } else {
      final h = (hostAddress ?? '').trim();
      if (h.isNotEmpty) params['host'] = h;
    }
    return baseUri
        .replace(
          path: baseUri.path.isEmpty ? '/' : baseUri.path,
          queryParameters: params,
        )
        .toString();
  }

  /// Extracts room invite parameters from a Web launch or deep-link URI.
  static InviteLaunchParams? parseInviteLaunch(Uri? uri) {
    if (uri == null || uri.queryParameters.isEmpty) return null;
    final rawRoom = (uri.queryParameters['room'] ?? '')
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final room = rawRoom.length > roomCodeLength
        ? rawRoom.substring(0, roomCodeLength)
        : rawRoom;

    final netRaw = (uri.queryParameters['net'] ?? '').trim().toLowerCase();
    ConnectionMode? mode;
    if (netRaw == 'online' || netRaw == 'internet' || netRaw == 'wss') {
      mode = ConnectionMode.internet;
    } else if (netRaw == 'lan' || netRaw == 'wifi' || netRaw == 'hotspot') {
      mode = ConnectionMode.lan;
    }

    final rawServer =
        (uri.queryParameters['server'] ?? uri.queryParameters['host'] ?? '')
            .trim();
    final rawSecure = (uri.queryParameters['secure'] ?? '').trim().toLowerCase();
    final secure = rawSecure == '1' || rawSecure == 'true'
        ? true
        : rawSecure == '0' || rawSecure == 'false'
        ? false
        : null;

    if (room.isEmpty && rawServer.isEmpty && mode == null) {
      return null;
    }

    return InviteLaunchParams(
      roomCode: room,
      connectionMode: mode,
      serverSignal: rawServer.isEmpty ? null : rawServer,
      secure: secure,
    );
  }
}
