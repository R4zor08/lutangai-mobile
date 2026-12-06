import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/ai/ai_profiles.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/networking/network_defaults.dart';

void main() {
  test('all 6 official maps and 4 track tiers match design specs', () {
    expect(MapCatalog.all.map((m) => m.id).toList(), <String>[
      'first-run',
      'the-crossing',
      'split-passage',
      'broken-grounds',
      'final-stretch',
      'endless-run',
    ]);
    expect(MapCatalog.raceMaps.length, 5);
    expect(MapCatalog.byId('endless-run').endless, isTrue);
    expect(MapCatalog.tracks[TrackLevel.insane]!.cpEvery, 2);
    expect(MapCatalog.tracks[TrackLevel.insane]!.speed, 1.15);
  });

  test('AI profiles, constants, and LAN networking defaults match Phase 5A baseline', () {
    expect(AIProfiles.profiles[Difficulty.easy]!.think, 0.14);
    expect(AIProfiles.profiles[Difficulty.expert]!.think, 0.05);
    expect(AIProfiles.aiNames.length, 10);

    expect(GameConstants.viewW, 640);
    expect(GameConstants.viewH, 360);
    expect(GameConstants.runnerW, 12);
    expect(GameConstants.runnerH, 18);

    expect(NetworkDefaults.defaultLanPort, 9000);
    expect(NetworkDefaults.maxRunners, 8);
    expect(NetworkDefaults.isPrivateIp('192.168.43.1'), isTrue);
    expect(NetworkDefaults.isPrivateIp('172.20.10.1'), isTrue);
    expect(NetworkDefaults.isPrivateIp('8.8.8.8'), isFalse);
    expect(NetworkDefaults.withLanPort('192.168.1.25'), '192.168.1.25:9000');
    expect(
      NetworkDefaults.serverWsUrl('192.168.1.25'),
      'ws://192.168.1.25:9000/ws',
    );
  });
}
