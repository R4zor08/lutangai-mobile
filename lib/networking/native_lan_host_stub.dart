import 'lan_network_info.dart';
import 'native_lan_host.dart';

bool isNativeLanHostSupported() => false;

Future<NativeLanHostServer> startNativeLanHostServer([
  NativeHostStartConfig config = const NativeHostStartConfig(),
]) async {
  throw UnsupportedError(
    'Native dart:io LAN hosting is supported on Android, Windows, iOS, macOS, and Linux — not in a web browser. Use a server relay URL on Web.',
  );
}

class UnusedStubHandle implements NativeHostedRoomHandle {
  @override
  String get code => '';

  @override
  String get hostId => '';

  @override
  void broadcast(Object data) {}

  @override
  void closeGuest(String guestId) {}

  @override
  Future<void> closeRoom({String reason = ''}) async {}

  @override
  bool sendToGuest(String guestId, Object data) => false;

  @override
  void setRacing(bool racing) {}
}

typedef StubAddressList = List<LanAddressInfo>;
