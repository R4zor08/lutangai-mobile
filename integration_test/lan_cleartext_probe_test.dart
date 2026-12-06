// On-device probe: can the app open a cleartext `ws://` socket to a non-
// localhost address (the situation for LAN play)?
//
//   dart run tool/ws_echo_server.dart            (on the PC)
//   flutter test integration_test/lan_cleartext_probe_test.dart -d <device> \
//       --dart-define=LAN_WS_URL=ws://10.0.2.2:9100/ws
//
// 10.0.2.2 is the emulator's alias for the host PC. For a physical device use
// the PC's LAN IPv4 and start the server with bind address 0.0.0.0.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

const _url = String.fromEnvironment('LAN_WS_URL');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cleartext ws:// round trip to a non-localhost host', (tester) async {
    expect(_url, isNotEmpty, reason: 'pass --dart-define=LAN_WS_URL=ws://host:port/ws');
    final channel = WebSocketChannel.connect(Uri.parse(_url));
    await channel.ready.timeout(const Duration(seconds: 15));
    channel.sink.add('lutangai-probe');
    final reply = await channel.stream.first.timeout(const Duration(seconds: 15));
    expect(reply, 'echo:lutangai-probe');
    await channel.sink.close();
  });
}
