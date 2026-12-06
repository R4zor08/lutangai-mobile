import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/race_ui_models.dart';
import 'lan_network_info.dart';
import 'network_defaults.dart';

bool supportsNativeInterfaceDetectionImpl() => false;

Future<List<LanAddressInfo>> detectLocalIpv4AddressesImpl() async =>
    const <LanAddressInfo>[];

Future<ServerHealthModel> checkServerHealthImpl(
  ServerConfigModel config, {
  required bool isLan,
  int? defaultPort,
}) async {
  final raw = config.signal.trim();
  if (raw.isEmpty) {
    return const ServerHealthModel(
      ok: false,
      message: 'No server address entered.',
    );
  }
  final port =
      defaultPort ??
      (isLan
          ? NetworkDefaults.defaultNativeLanPort
          : NetworkDefaults.defaultLanPort);
  final host = NetworkDefaults.splitHostAndPort(raw).host;
  if (!isLan && !config.secure && NetworkDefaults.requiresTlsForOnline(host)) {
    return const ServerHealthModel(
      ok: false,
      message: 'Online matches require secure WebSockets (wss://).',
    );
  }
  final wsUrl = NetworkDefaults.serverWsUrl(
    raw,
    secure: isLan
        ? false
        : (config.secure || NetworkDefaults.requiresTlsForOnline(host)),
    defaultPort: port,
  );
  if (wsUrl.isEmpty) {
    return const ServerHealthModel(
      ok: false,
      message: 'Invalid server address.',
    );
  }

  WebSocketChannel? channel;
  try {
    channel = WebSocketChannel.connect(Uri.parse(wsUrl));
    await channel.ready.timeout(const Duration(seconds: 4));
    final t0 = DateTime.now().millisecondsSinceEpoch;
    channel.sink.add(
      jsonEncode(<String, dynamic>{'type': 'ws-ping', 't0': t0}),
    );
    final first = await channel.stream.first.timeout(
      const Duration(seconds: 3),
    );
    final rtt = DateTime.now().millisecondsSinceEpoch - t0;
    final decoded = jsonDecode(first.toString());
    if (decoded is Map && decoded['type'] == 'ws-pong') {
      return ServerHealthModel(
        ok: true,
        message: 'Reachable via $wsUrl (${rtt}ms)',
      );
    }
    return ServerHealthModel(ok: true, message: 'Connected to $wsUrl');
  } catch (e) {
    return ServerHealthModel(
      ok: false,
      message: 'Not reachable at $wsUrl ($e)',
    );
  } finally {
    await channel?.sink.close();
  }
}
