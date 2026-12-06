import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/networking/network_defaults.dart';
import 'package:lutangai/networking/protocol.dart';

RacerAuthState _sampleRacer({
  required String id,
  double x = 120,
  double y = 260,
  bool finished = false,
  double? finishTime,
}) {
  return RacerAuthState(
    id: id,
    x: x,
    y: y,
    vy: 0,
    g: 1,
    grounded: true,
    airSwitch: false,
    blocked: false,
    blockedTime: 0,
    zoneX: -999,
    dead: false,
    cause: '',
    respawnTimer: 0,
    protect: 0,
    finished: finished,
    finishTime: finishTime,
    eliminated: false,
    eliminatedAt: null,
    bestX: x,
    lastCheckpoint: 0,
    lastDeathCp: -1,
    cpDeaths: 0,
    switches: 3,
    deaths: 0,
    perfects: 1,
    boost: 0.2,
    meter: 0.5,
    sprint: 0,
    overdrive: false,
    stumble: 0,
    padX: -999,
    orbX: -999,
    skill: SkillKind.uppercut,
    knock: 0,
    emote: -1,
    emoteN: 0,
  );
}

void main() {
  group('NetworkDefaults', () {
    test(
      'native LAN port defaults to 8080 while legacy Node default remains 9000',
      () {
        expect(NetworkDefaults.defaultNativeLanPort, 8080);
        expect(NetworkDefaults.defaultLanPort, 9000);
        expect(
          NetworkDefaults.alternativeLanPorts,
          containsAll(<int>[8080, 8081, 8082, 9000]),
        );
        expect(
          NetworkDefaults.withNativeLanPort('192.168.43.1'),
          '192.168.43.1:8080',
        );
        expect(
          NetworkDefaults.withLanPort('192.168.1.25'),
          '192.168.1.25:9000',
        );
        expect(
          NetworkDefaults.serverWsUrl('192.168.43.1', defaultPort: 8080),
          'ws://192.168.43.1:8080/ws',
        );
      },
    );

    test('online non-private hosts enforce wss:// and https:// without weakening TLS', () {
      expect(NetworkDefaults.requiresTlsForOnline('play.lutangai.app'), isTrue);
      expect(NetworkDefaults.requiresTlsForOnline('192.168.1.50'), isFalse);
      expect(NetworkDefaults.requiresTlsForOnline('172.20.10.1'), isFalse);
      expect(NetworkDefaults.requiresTlsForOnline('10.0.2.2'), isFalse);

      // Bare public hostname automatically upgrades to wss:// / https://
      expect(
        NetworkDefaults.serverWsUrl('play.lutangai.app', requireTls: true),
        'wss://play.lutangai.app/ws',
      );
      expect(
        NetworkDefaults.serverHttpUrl('play.lutangai.app', requireTls: true),
        'https://play.lutangai.app/health',
      );

      // Explicit insecure ws:// or http:// is rejected when requireTls: true
      expect(
        NetworkDefaults.serverWsUrl('ws://play.lutangai.app', requireTls: true),
        isEmpty,
      );
      expect(
        NetworkDefaults.serverHttpUrl(
          'http://play.lutangai.app',
          requireTls: true,
        ),
        isEmpty,
      );
      // Explicit wss:// on custom port stays intact
      expect(
        NetworkDefaults.serverWsUrl(
          'wss://play.lutangai.app:9443',
          requireTls: true,
        ),
        'wss://play.lutangai.app:9443/ws',
      );
    });

    test('isReachableLanIpv4 excludes loopback, link-local, and 0.0.0.0', () {
      expect(NetworkDefaults.isReachableLanIpv4('192.168.43.1'), isTrue);
      expect(NetworkDefaults.isReachableLanIpv4('10.0.0.15'), isTrue);
      expect(NetworkDefaults.isReachableLanIpv4('172.20.10.2'), isTrue);
      expect(NetworkDefaults.isReachableLanIpv4('127.0.0.1'), isFalse);
      expect(NetworkDefaults.isReachableLanIpv4('169.254.12.8'), isFalse);
      expect(NetworkDefaults.isReachableLanIpv4('0.0.0.0'), isFalse);
    });

    test('Web invite URLs, invite launch parsing, and default online server config work cleanly', () {
      // Offline native builds keep online relay empty unless configured.
      final offlineCfg = NetworkDefaults.defaultOnlineServerConfig(isWeb: false);
      expect(offlineCfg.signal, isEmpty);
      expect(offlineCfg.secure, isFalse);

      // HTTPS Web origin automatically uses same-origin WSS relay.
      final httpsPortCfg = NetworkDefaults.defaultOnlineServerConfig(
        isWeb: true,
        baseUri: Uri.parse('https://play.lutangai.app:8443/multiplayer/host'),
      );
      expect(httpsPortCfg.signal, 'play.lutangai.app:8443');
      expect(httpsPortCfg.secure, isTrue);

      final httpsCfg = NetworkDefaults.defaultOnlineServerConfig(
        isWeb: true,
        baseUri: Uri.parse('https://play.lutangai.app/'),
      );
      expect(httpsCfg.signal, 'play.lutangai.app');
      expect(httpsCfg.secure, isTrue);

      // Plain HTTP origin does not force TLS endpoint automatically.
      final httpCfg = NetworkDefaults.defaultOnlineServerConfig(
        isWeb: true,
        baseUri: Uri.parse('http://localhost:9000/'),
      );
      expect(httpCfg.signal, isEmpty);

      final invite = NetworkDefaults.buildWebInviteUrl(
        Uri.parse('https://play.lutangai.app/lobby?old=1#hash'),
        roomCode: 'ab34k',
        isOnline: true,
        serverSignal: 'relay.lutangai.app',
      );
      expect(
        invite,
        'https://play.lutangai.app/lobby?room=AB34K&net=online&server=relay.lutangai.app#hash',
      );

      final parsedOnline = NetworkDefaults.parseInviteLaunch(Uri.parse(invite));
      expect(parsedOnline, isNotNull);
      expect(parsedOnline!.roomCode, 'AB34K');
      expect(parsedOnline.connectionMode, ConnectionMode.internet);
      expect(parsedOnline.serverSignal, 'relay.lutangai.app');

      final parsedLan = NetworkDefaults.parseInviteLaunch(
        Uri.parse('http://127.0.0.1/?room=xy9z2&net=lan&host=192.168.43.1:8080'),
      );
      expect(parsedLan, isNotNull);
      expect(parsedLan!.roomCode, 'XY9Z2');
      expect(parsedLan.connectionMode, ConnectionMode.lan);
      expect(parsedLan.serverSignal, '192.168.43.1:8080');

      expect(
        NetworkDefaults.parseInviteLaunch(Uri.parse('https://play.lutangai.app/')),
        isNull,
      );
    });
  });

  group('Protocol v3 wire codec', () {
    test('round-trips every message variant cleanly', () {
      final messages = <NetMsg>[
        const HelloMsg(
          v: protocolVersion,
          name: 'Ryan',
          charId: 'ember',
          token: 'tok-123',
          genVersion: 'g5',
        ),
        const WelcomeMsg(id: 'guest-1', race: null),
        const ProfileMsg(name: 'Racer2', charId: 'volt'),
        const ReadyMsg(ready: true),
        const RosterMsg(
          members: <LobbyMember>[
            LobbyMember(
              id: 'host-1',
              name: 'Host',
              charId: 'blaze',
              isHost: true,
              ready: true,
              ping: 0,
              quality: ConnectionQuality.good,
            ),
            LobbyMember(
              id: 'guest-1',
              name: 'Guest',
              charId: 'ember',
              isHost: false,
              ready: true,
              ping: 18,
              quality: ConnectionQuality.good,
            ),
          ],
          settings: RoomSettingsModel(
            mode: GameMode.solo,
            mapId: 'the-crossing',
            length: RaceLength.standard,
            bots: 2,
            difficulty: Difficulty.normal,
            track: TrackLevel.normal,
            skills: true,
            style: RaceStyle.arcade,
          ),
          rematch: <String>['host-1'],
          away: <String>['guest-1'],
          racing: true,
        ),
        const RematchMsg(),
        const StartMsg(
          race: RaceStart(
            seed: 987654321,
            settings: RoomSettingsModel(mapId: 'first-run'),
            humans: <OnlineRunner>[
              OnlineRunner(id: 'host-1', name: 'Host', charId: 'blaze'),
              OnlineRunner(id: 'guest-1', name: 'Guest', charId: 'ember'),
            ],
            bots: <OnlineRunner>[
              OnlineRunner(id: 'bot-0', name: 'Tala', charId: 'tide'),
            ],
            startAt: 1733300000000,
            genVersion: 'g5',
          ),
        ),
        const InputMsg(
          seed: 987654321,
          seq: 1,
          tick: 12,
          action: InputAction.switchGravity,
        ),
        const InputMsg(
          seed: 987654321,
          seq: 2,
          tick: 15,
          action: InputAction.emote,
          emote: 3,
        ),
        SnapshotMsg(
          seed: 987654321,
          tick: 42,
          ack: const <String, int>{'guest-1': 2},
          chaseX: 12.5,
          nextKnock: 4.5,
          over: false,
          racers: <RacerAuthState>[
            _sampleRacer(id: 'host-1', x: 340),
            _sampleRacer(id: 'guest-1', x: 325),
          ],
          events: const <SnapshotEvent>[
            CastSnapshotEvent(
              id: 'host-1',
              skill: SkillKind.uppercut,
              targets: <String>['guest-1'],
            ),
            BumpSnapshotEvent(id: 'host-1', target: 'guest-1'),
          ],
        ),
        const HostClosedMsg(reason: 'Host left'),
        const LeftMsg(id: 'guest-1'),
        const PingMsg(t0: 1234.5, rtt: 14),
        const PongMsg(t0: 1234.5, host: 1733300000050),
        const FullMsg(),
        const BusyMsg(),
      ];

      for (final msg in messages) {
        final parsed = NetMsg.parse(msg.toJson());
        expect(parsed, isNotNull, reason: 'Failed to parse ${msg.runtimeType}');
        expect(parsed!.runtimeType, msg.runtimeType);
      }
    });

    test('rejects invalid protocol versions, out-of-range fields, and NaN payloads', () {
      expect(
        NetMsg.parse(<String, dynamic>{
          'type': 'hello',
          'v': 2,
          'name': 'Ryan',
          'charId': 'ember',
        }),
        isNull,
      );
      expect(
        NetMsg.parse(<String, dynamic>{
          'type': 'input',
          'seed': 1,
          'seq': 0,
          'tick': 0,
          'action': 'switch',
        }),
        isNull,
      );
      expect(
        NetMsg.parse(<String, dynamic>{
          'type': 'snapshot',
          'seed': 1,
          'tick': 0,
          'ack': const <String, int>{},
          'chaseX': double.nan,
          'nextKnock': 0,
          'over': false,
          'racers': const <dynamic>[],
        }),
        isNull,
      );
      expect(NetMsg.parse('not-a-map'), isNull);
    });
  });

  group('InputGuard & Clock Sync', () {
    test(
      'accepts monotonic in-window input and rejects stale/flooded input',
      () {
        final guard = InputGuard();
        const g1 = 'guest-1';

        expect(
          guard
              .accept(
                g1,
                const InputMsg(
                  seed: 1,
                  seq: 1,
                  tick: 10,
                  action: InputAction.switchGravity,
                ),
                10,
                1000,
              )
              .ok,
          isTrue,
        );
        // Duplicate seq rejected
        expect(
          guard
              .accept(
                g1,
                const InputMsg(
                  seed: 1,
                  seq: 1,
                  tick: 11,
                  action: InputAction.switchGravity,
                ),
                11,
                1010,
              )
              .ok,
          isFalse,
        );
        // Out of tick window rejected
        expect(
          guard
              .accept(
                g1,
                const InputMsg(
                  seed: 1,
                  seq: 2,
                  tick: 99,
                  action: InputAction.sprint,
                ),
                11,
                1020,
              )
              .ok,
          isFalse,
        );
        // Flood protection (>28 per sec)
        var rejectedRate = false;
        for (var i = 0; i < 35; i++) {
          final v = guard.accept(
            g1,
            InputMsg(
              seed: 1,
              seq: 10 + i,
              tick: 12,
              action: InputAction.switchGravity,
            ),
            12,
            2000 + i,
          );
          if (!v.ok) {
            rejectedRate = true;
            break;
          }
        }
        expect(rejectedRate, isTrue);
      },
    );

    test('clockOffset picks lowest-RTT sample and racePhase computes synced lights & clock', () {
      final est = clockOffset(const <PingSample>[
        PingSample(t0: 1000, host: 1580, t1: 1120), // rtt 120, spike
        PingSample(
          t0: 2000,
          host: 2510,
          t1: 2020,
        ), // rtt 20, offset = 2510 + 10 - 2020 = 500
      ]);
      expect(est, isNotNull);
      expect(est!.rtt, closeTo(20, 0.01));
      expect(est.offset, closeTo(500, 0.01));
      expect(qualityForPing(est.rtt), ConnectionQuality.good);
      expect(qualityForPing(85), ConnectionQuality.fair);
      expect(qualityForPing(220), ConnectionQuality.poor);

      const startAt = 10000;
      final lineup = racePhase(startAt + 500, startAt, lineupTimeSeconds);
      expect(lineup.lights, 0);
      expect(lineup.raceTime, 0);

      final go = racePhase(
        startAt + ((lineupTimeSeconds + goAfterSeconds + 1.25) * 1000).round(),
        startAt,
        lineupTimeSeconds,
      );
      expect(go.lights, 4);
      expect(go.raceTime, closeTo(1.25, 0.01));
    });
  });
}
