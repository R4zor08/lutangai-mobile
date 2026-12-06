import '../models/race_ui_models.dart';
import 'lan_network_info_stub.dart'
    if (dart.library.io) 'lan_network_info_io.dart'
    as impl;

class LanAddressInfo {
  const LanAddressInfo({
    required this.interfaceName,
    required this.address,
    required this.isPrivate,
    required this.isLikelyHotspot,
    required this.isVirtualAdapter,
    required this.transportLabel,
  });

  final String interfaceName;
  final String address;
  final bool isPrivate;
  final bool isLikelyHotspot;
  final bool isVirtualAdapter;
  final String transportLabel;

  String addressWithPort(int port) => '$address:$port';
}

abstract final class LanNetworkInfo {
  static bool get supportsNativeInterfaceDetection =>
      impl.supportsNativeInterfaceDetectionImpl();

  static Future<List<LanAddressInfo>> detectLocalIpv4Addresses() =>
      impl.detectLocalIpv4AddressesImpl();

  static Future<ServerHealthModel> checkServerHealth(
    ServerConfigModel config, {
    required bool isLan,
    int? defaultPort,
  }) => impl.checkServerHealthImpl(
    config,
    isLan: isLan,
    defaultPort: defaultPort,
  );

  /// Sorts candidate local IPv4 addresses so reachable Wi-Fi / mobile hotspot
  /// interfaces appear first and virtual adapters (WSL, Docker, VPN) last.
  static List<LanAddressInfo> sortAddresses(Iterable<LanAddressInfo> items) {
    final list = items.toList();
    list.sort((a, b) {
      final cellularCmp = (_isCellular(a) ? 1 : 0).compareTo(
        _isCellular(b) ? 1 : 0,
      );
      if (cellularCmp != 0) return cellularCmp;
      final virtualCmp = (a.isVirtualAdapter ? 1 : 0).compareTo(
        b.isVirtualAdapter ? 1 : 0,
      );
      if (virtualCmp != 0) return virtualCmp;
      final privateCmp = (b.isPrivate ? 1 : 0).compareTo(a.isPrivate ? 1 : 0);
      if (privateCmp != 0) return privateCmp;
      final hotspotCmp = (b.isLikelyHotspot ? 1 : 0).compareTo(
        a.isLikelyHotspot ? 1 : 0,
      );
      if (hotspotCmp != 0) return hotspotCmp;
      return a.address.compareTo(b.address);
    });
    return list;
  }

  static bool _isCellular(LanAddressInfo a) =>
      isLikelyCellularInterfaceName(a.interfaceName) ||
      a.transportLabel == 'Cellular';

  /// Best Wi-Fi / hotspot candidate for auto-fill (never cellular/public).
  static LanAddressInfo? preferredLanAddress(Iterable<LanAddressInfo> items) {
    final sorted = sortAddresses(items);
    for (final a in sorted) {
      if (a.isVirtualAdapter) continue;
      if (_isCellular(a)) continue;
      if (!a.isPrivate) continue;
      return a;
    }
    return null;
  }

  static bool isVirtualInterfaceName(String name) {
    final lower = name.toLowerCase();
    return lower.contains('vethernet') ||
        lower.contains('wsl') ||
        lower.contains('docker') ||
        lower.contains('hyper-v') ||
        lower.contains('vbox') ||
        lower.contains('vmware') ||
        lower.contains('vmnet') ||
        lower.contains('tailscale') ||
        lower.contains('wireguard') ||
        lower.contains('wg') ||
        lower.contains('tun') ||
        lower.contains('tap') ||
        lower.contains('zerotier') ||
        lower.contains('loopback');
  }

  /// Mobile data / modem interfaces that must not be preferred for LAN play.
  static bool isLikelyCellularInterfaceName(String name) {
    final lower = name.toLowerCase();
    return lower.contains('rmnet') ||
        lower.contains('ccmni') ||
        lower.contains('pdp') ||
        lower.contains('wwan') ||
        lower.contains('mobile') ||
        lower.contains('cellular') ||
        lower.contains('radio') ||
        lower.contains('rndis_data') ||
        lower.startsWith('usb') && lower.contains('modem') ||
        lower.contains('clat') ||
        lower.contains('v4-rmnet');
  }

  static bool isHotspotOrWifiAddress(String ifaceName, String ip) {
    final lower = ifaceName.toLowerCase();
    if (ip.startsWith('192.168.43.') ||
        ip.startsWith('192.168.137.') ||
        ip.startsWith('172.20.10.')) {
      return true;
    }
    return lower.contains('wlan') ||
        lower.contains('wi-fi') ||
        lower.contains('wifi') ||
        lower.contains('ap') ||
        lower.contains('swlan') ||
        lower.contains('hotspot') ||
        lower.contains('rndis') ||
        lower == 'en0';
  }

  static String classifyTransport(String ifaceName, String ip) {
    if (ip.startsWith('192.168.43.')) return 'Android Hotspot';
    if (ip.startsWith('192.168.137.')) return 'Windows Hotspot';
    if (ip.startsWith('172.20.10.')) return 'iOS Hotspot';
    if (isVirtualInterfaceName(ifaceName)) return 'Virtual Adapter';
    final lower = ifaceName.toLowerCase();
    if (lower.contains('ap') ||
        lower.contains('swlan') ||
        lower.contains('hotspot')) {
      return 'Mobile Hotspot';
    }
    if (lower.contains('wlan') ||
        lower.contains('wi-fi') ||
        lower.contains('wifi') ||
        lower == 'en0') {
      return 'Wi-Fi';
    }
    if (isLikelyCellularInterfaceName(ifaceName)) return 'Cellular';
    if (lower.contains('eth') ||
        lower.contains('en') ||
        lower.contains('ethernet')) {
      return 'Ethernet';
    }
    return ifaceName.isEmpty ? 'Local Network' : ifaceName;
  }

  /// Derives a best-effort `/24` broadcast address (`a.b.c.255`) for local IPv4.
  static String? directedBroadcastFor(String ipv4) {
    final parts = ipv4.split('.');
    if (parts.length != 4) return null;
    if (parts.any((p) => int.tryParse(p) == null)) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.255';
  }
}
