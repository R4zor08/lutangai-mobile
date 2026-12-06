// Minimal WebSocket echo server used to verify cleartext `ws://` LAN
// connectivity from a real Android device or emulator.
//
//   dart run tool/ws_echo_server.dart [port] [bindAddress]
//
// Defaults to 127.0.0.1:9100. From the Android emulator the host is reachable
// at 10.0.2.2. Use bindAddress 0.0.0.0 to test from a physical device on the
// same Wi-Fi (then connect to the PC's LAN IPv4 address).
import 'dart:io';

Future<void> main(List<String> args) async {
  final port = args.isNotEmpty ? int.parse(args[0]) : 9100;
  final bind = args.length > 1 ? args[1] : '127.0.0.1';
  final server = await HttpServer.bind(bind, port);
  stdout.writeln('ws echo server listening on ws://$bind:$port/ws');
  await for (final req in server) {
    if (!WebSocketTransformer.isUpgradeRequest(req)) {
      req.response
        ..statusCode = HttpStatus.ok
        ..write('lutangai ws echo ok');
      await req.response.close();
      continue;
    }
    final socket = await WebSocketTransformer.upgrade(req);
    stdout.writeln('client connected from ${req.connectionInfo?.remoteAddress.address}');
    socket.listen(
      (data) => socket.add('echo:$data'),
      onDone: () => stdout.writeln('client disconnected'),
    );
  }
}
