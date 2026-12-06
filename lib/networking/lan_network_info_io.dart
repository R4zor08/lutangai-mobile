import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/race_ui_models.dart';
import 'lan_network_info.dart';
import 'network_defaults.dart';

bool supportsNativeInterfaceDetectionImpl() => true;

Future<List<LanAddressInfo>> detectLocalIpv4AddressesImpl() async {
  final results = <LanAddressInfo>[];
  final seen = <String>{};
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );
    for (final iface in interfaces) {
      final cellular = LanNetworkInfo.isLikelyCellularInterfaceName(iface.name);
      for (final addr in iface.addresses) {
        final ip = addr.address.trim();
        if (!NetworkDefaults.isReachableLanIpv4(ip)) continue;
        if (!seen.add(ip)) continue;
        final isPrivate = NetworkDefaults.isPrivateIp(ip);
        // Skip public cellular IPs entirely; keep private only if somehow named cellular.
        if (cellular && !isPrivate) continue;
        final isVirtual = LanNetworkInfo.isVirtualInterfaceName(iface.name);
        final isHotspot = !isVirtual &&
            !cellular &&
            LanNetworkInfo.isHotspotOrWifiAddress(iface.name, ip);
        results.add(
          LanAddressInfo(
            interfaceName: iface.name,
            address: ip,
            isPrivate: isPrivate,
            isLikelyHotspot: isHotspot,
            isVirtualAdapter: isVirtual || cellular,
            transportLabel: LanNetworkInfo.classifyTransport(iface.name, ip),
          ),
        );
      }
    }
  } catch (_) {}
  return LanNetworkInfo.sortAddresses(results);
}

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
  final requireTls = !isLan && NetworkDefaults.requiresTlsForOnline(host);

  if (requireTls && !config.secure && raw.toLowerCase().startsWith('ws://')) {
    return const ServerHealthModel(
      ok: false,
      message: 'Online public servers must use https:// / wss:// (TLS).',
    );
  }

  final secure = isLan ? config.secure : (config.secure || requireTls);
  final healthUrl = NetworkDefaults.serverHttpUrl(
    raw,
    secure: secure,
    path: NetworkDefaults.healthEndpoint,
    defaultPort: port,
  );
  if (healthUrl.isEmpty) {
    return const ServerHealthModel(
      ok: false,
      message: 'Invalid server address.',
    );
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final uri = Uri.parse(healthUrl);
    final req = await client.getUrl(uri).timeout(const Duration(seconds: 4));
    final res = await req.close().timeout(const Duration(seconds: 4));
    final body = await utf8.decoder
        .bind(res)
        .join()
        .timeout(const Duration(seconds: 4));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return ServerHealthModel(
        ok: false,
        message: 'Server returned HTTP ${res.statusCode} at $healthUrl',
      );
    }
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['ok'] != true) {
      return const ServerHealthModel(
        ok: false,
        message: 'Unexpected /health response payload.',
      );
    }
    final name = decoded['name'] ?? 'lutangai-server';
    final wsPath = decoded['wsPath'] ?? NetworkDefaults.wsPath;
    final rooms = decoded['rooms'] ?? 0;
    final clients = decoded['wsClients'] ?? 0;
    final scheme = secure ? 'wss' : 'ws';
    return ServerHealthModel(
      ok: true,
      message:
          'Reachable ($name · $scheme $wsPath · $rooms room(s), $clients client(s))',
    );
  } on HandshakeException catch (e) {
    return ServerHealthModel(
      ok: false,
      message: 'TLS verification failed: ${e.message}',
    );
  } on TimeoutException {
    return ServerHealthModel(
      ok: false,
      message:
          'Timed out reaching $healthUrl (check Wi-Fi/hotspot or firewall).',
    );
  } on SocketException catch (e) {
    return ServerHealthModel(
      ok: false,
      message: 'Unreachable at $healthUrl (${e.message})',
    );
  } catch (e) {
    return ServerHealthModel(ok: false, message: 'Health check failed: $e');
  } finally {
    client.close(force: true);
  }
}
