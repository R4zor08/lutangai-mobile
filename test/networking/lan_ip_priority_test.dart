import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/networking/lan_network_info.dart';

void main() {
  group('LAN IP priority', () {
    test('prefers private Wi-Fi/hotspot over cellular and virtual adapters', () {
      final ranked = LanNetworkInfo.sortAddresses(<LanAddressInfo>[
        const LanAddressInfo(
          interfaceName: 'rmnet0',
          address: '10.64.1.2',
          isPrivate: true,
          isLikelyHotspot: false,
          isVirtualAdapter: true,
          transportLabel: 'Cellular',
        ),
        const LanAddressInfo(
          interfaceName: 'vEthernet (WSL)',
          address: '172.22.0.1',
          isPrivate: true,
          isLikelyHotspot: false,
          isVirtualAdapter: true,
          transportLabel: 'Virtual Adapter',
        ),
        const LanAddressInfo(
          interfaceName: 'wlan0',
          address: '192.168.1.42',
          isPrivate: true,
          isLikelyHotspot: true,
          isVirtualAdapter: false,
          transportLabel: 'Wi-Fi',
        ),
        const LanAddressInfo(
          interfaceName: 'swlan0',
          address: '192.168.43.1',
          isPrivate: true,
          isLikelyHotspot: true,
          isVirtualAdapter: false,
          transportLabel: 'Android Hotspot',
        ),
      ]);

      expect(ranked.first.address, anyOf('192.168.43.1', '192.168.1.42'));
      expect(
        LanNetworkInfo.preferredLanAddress(ranked)!.address,
        anyOf('192.168.43.1', '192.168.1.42'),
      );
      expect(
        LanNetworkInfo.isLikelyCellularInterfaceName('rmnet_data1'),
        isTrue,
      );
      expect(LanNetworkInfo.isLikelyCellularInterfaceName('wlan0'), isFalse);
    });
  });
}
