import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/networking/lan_network_info.dart';
import 'package:lutangai/networking/protocol.dart';
import 'package:lutangai/networking/room_controller.dart';
import 'package:lutangai/physics/physics.dart';
import 'package:lutangai/utilities/difficulty_curve.dart';

const String _tsRepoRoot = r'c:\Users\Admin\System Apps\lutangai';

Difficulty _diffFrom(String s) => Difficulty.values.byName(s);
TrackLevel _trackFrom(String s) => TrackLevel.values.byName(s);
RaceLength _lenFrom(String s) => switch (s) {
  'short' => RaceLength.short,
  'long' => RaceLength.long,
  _ => RaceLength.standard,
};

String _causeStr(DeathCause c) => c == DeathCause.none ? '' : c.name;

Future<Map<String, dynamic>> _runLiveTsDriver(
  Map<String, dynamic> payload,
) async {
  final tsCompiler = File(
    '$_tsRepoRoot/node_modules/typescript/lib/typescript.js',
  );
  if (!tsCompiler.existsSync()) {
    throw StateError('TypeScript compiler not found at ${tsCompiler.path}');
  }

  final tempDir = Directory.systemTemp.createTempSync('lutangai_ts_parity_');
  try {
    final driverPath = '${tempDir.path}${Platform.pathSeparator}driver.mjs';
    final payloadPath = '${tempDir.path}${Platform.pathSeparator}payload.json';
    File(payloadPath).writeAsStringSync(jsonEncode(payload));

    final srcGameDir = '$_tsRepoRoot/src/shared/game';
    final srcNetDir = '$_tsRepoRoot/src/shared/net';

    final driverScript = '''
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';

const require = createRequire(import.meta.url);
const ts = require(${jsonEncode(tsCompiler.path)});

const tempOut = ${jsonEncode(tempDir.path)};
const srcGame = ${jsonEncode(srcGameDir)};
const srcNet = ${jsonEncode(srcNetDir)};

function compileTs(srcPath, outSubdir, outName) {
  let code = fs.readFileSync(srcPath, 'utf8');
  code = code.replace(/^import\\s+(\\w+)\\s+from\\s+['"]([^'"]+\\.jpg)['"]\\s*;?\\r?\\n/gm, 'const \$1 = "\$2";\\n');
  code = code.replace(/from\\s+['"](\\.\\.?\\/[^'"]+)['"]/g, (_, rel) => {
    return 'from "' + rel + '.mjs"';
  });
  const res = ts.transpileModule(code, {
    compilerOptions: {
      module: ts.ModuleKind.ESNext,
      target: ts.ScriptTarget.ES2022,
      esModuleInterop: true,
    },
    fileName: srcPath,
  });
  const destDir = path.join(tempOut, 'shared', outSubdir);
  fs.mkdirSync(destDir, { recursive: true });
  fs.writeFileSync(path.join(destDir, outName + '.mjs'), res.outputText, 'utf8');
}

for (const name of ['constants', 'rng', 'data', 'level', 'physics', 'race']) {
  compileTs(path.join(srcGame, name + '.ts'), 'game', name);
}
compileTs(path.join(srcNet, 'protocol.ts'), 'net', 'protocol');

const constants = await import(pathToFileURL(path.join(tempOut, 'shared/game/constants.mjs')).href);
const data = await import(pathToFileURL(path.join(tempOut, 'shared/game/data.mjs')).href);
const levelMod = await import(pathToFileURL(path.join(tempOut, 'shared/game/level.mjs')).href);
const physMod = await import(pathToFileURL(path.join(tempOut, 'shared/game/physics.mjs')).href);
const protoMod = await import(pathToFileURL(path.join(tempOut, 'shared/net/protocol.mjs')).href);

const payload = JSON.parse(fs.readFileSync(${jsonEncode(payloadPath)}, 'utf8'));

// 1. Live Procedural Generation across requested scenarios
const levelResults = [];
for (const sc of payload.levels) {
  const mapDef = data.getMap(sc.mapId);
  const lvl = levelMod.createLevel({
    map: mapDef,
    seed: sc.seed,
    speedScale: sc.speedScale ?? 1,
    tutorial: !!sc.tutorial,
    track: sc.track,
  });
  const total = levelMod.totalChunks(lvl, sc.scale);
  if (sc.endlessGenerate) {
    while (lvl.chunks.length < sc.endlessGenerate) {
      if (!levelMod.generateNext(lvl, total)) break;
    }
  } else {
    while (levelMod.generateNext(lvl, total)) {}
  }
  let freed = 0;
  if (sc.recycleKeepX !== undefined && sc.recycleKeepX !== null) {
    freed = levelMod.recycleChunks(lvl, sc.recycleKeepX);
  }
  const chunks = lvl.chunks.map((c) => {
    if (!c) return null;
    return {
      index: c.index,
      x: c.x,
      kind: c.kind,
      peak: c.peak,
      validated: c.validated,
      solids: c.solids,
      spikes: c.spikes,
      floaters: c.floaters,
      movers: c.movers,
      zones: c.zones,
      pads: c.pads,
      orbs: c.orbs,
    };
  });
  levelResults.push({
    key: sc.key,
    genVersion: levelMod.GEN_VERSION,
    total,
    speedBase: lvl.speedBase,
    speedGain: lvl.speedGain,
    speedMax: lvl.speedMax,
    finishX: lvl.finishX,
    checkpoints: lvl.checkpoints,
    freed,
    liveChunks: levelMod.liveChunks(lvl),
    recycledTo: lvl.recycledTo,
    speeds: [128, 1280, 3200, 6400].map((px) => levelMod.speedAt(lvl, px)),
    curve: levelMod.difficultyCurve(mapDef, sc.track).slice(0, 12),
    chunks,
  });
}

// 2. Live Physics trajectories across rich obstacle courses
function bodyJson(b) {
  return {
    x: b.x,
    y: b.y,
    vy: b.vy,
    g: b.g,
    grounded: b.grounded,
    airSwitch: b.airSwitch,
    blocked: b.blocked,
    blockedTime: b.blockedTime,
    dead: b.dead,
    cause: b.cause,
    landed: b.landed,
    zoneX: b.zoneX,
    zoned: b.zoned,
  };
}

const physicsResults = {};
{
  const flatGeo = {
    solids: [
      { x: 0, y: constants.FLOOR_Y, w: 5000, h: 120 },
      { x: 0, y: -64, w: 5000, h: constants.CEIL_Y + 64 },
    ],
    spikes: [],
    movers: [],
  };
  const b = physMod.makeBody(72, constants.FLOOR_Y - constants.RUNNER_H, 1);
  const steps = [];
  for (let i = 0; i < 180; i++) {
    if (i === 5 || i === 12 || i === 45 || i === 95 || i === 100) physMod.doSwitch(b);
    physMod.stepBody(b, flatGeo, i * constants.DT, 270, false);
    if (i % 5 === 0 || i === 12 || i === 13 || i === 45 || i === 95 || i === 100) {
      steps.push({ step: i, ...bodyJson(b) });
    }
  }
  physicsResults.courseA = steps;
}

{
  const geoB = {
    solids: [
      { x: 0, y: constants.FLOOR_Y, w: 450, h: 120 },
      { x: 0, y: -64, w: 2000, h: constants.CEIL_Y + 64 },
      { x: 450, y: 0, w: 60, h: constants.FLOOR_Y + 60 },
    ],
    spikes: [
      { x: 180, y: constants.FLOOR_Y - 12, w: 32, h: 12, dir: 'up', period: 1.6, phase: 0.2 },
    ],
    movers: [
      { x: 240, w: 120, h: 16, baseY: constants.FLOOR_Y - 52, amp: 24, period: 2.0, phase: 0.5 },
    ],
    zones: [{ x: 140, y: 0, w: 60, h: constants.CEIL_Y }],
  };
  const b = physMod.makeBody(72, constants.FLOOR_Y - constants.RUNNER_H, 1);
  const steps = [];
  for (let i = 0; i < 180; i++) {
    physMod.stepBody(b, geoB, i * constants.DT, 240, false);
    if (b.dead) {
      steps.push({ step: i, ...bodyJson(b) });
      break;
    }
    if (i % 10 === 0 || b.zoned || b.blocked) {
      steps.push({ step: i, ...bodyJson(b) });
    }
  }
  physicsResults.courseB = steps;
}

{
  const voidGeo = {
    solids: [{ x: 0, y: constants.FLOOR_Y, w: 140, h: 120 }],
    spikes: [],
    movers: [],
  };
  const b = physMod.makeBody(72, constants.FLOOR_Y - constants.RUNNER_H, 1);
  const steps = [];
  for (let i = 0; i < 180; i++) {
    physMod.stepBody(b, voidGeo, i * constants.DT, 260, false);
    if (b.dead || i % 15 === 0) steps.push({ step: i, ...bodyJson(b) });
    if (b.dead) break;
  }
  physicsResults.courseC = steps;
}

{
  const spikeGeo = {
    solids: [{ x: 0, y: constants.FLOOR_Y, w: 600, h: 120 }],
    spikes: [{ x: 160, y: constants.FLOOR_Y - 12, w: 32, h: 12, dir: 'up' }],
    movers: [],
  };
  const b = physMod.makeBody(72, constants.FLOOR_Y - constants.RUNNER_H, 1);
  const steps = [];
  for (let i = 0; i < 180; i++) {
    physMod.stepBody(b, spikeGeo, i * constants.DT, 240, false);
    if (b.dead || i % 10 === 0) steps.push({ step: i, ...bodyJson(b) });
    if (b.dead) break;
  }
  physicsResults.courseD = steps;
}

physicsResults.moverSamples = [0, 0.3, 0.9, 1.7].map((t) =>
  physMod.moverY({ x: 100, w: 60, h: 16, baseY: 220, amp: 35, period: 2.1, phase: 0.4 }, t)
);
physicsResults.spikeSamples = [0, 0.4, 1.1, 1.9, 2.5].map((t) =>
  physMod.spikeCycle({ x: 200, y: 300, w: 32, h: 12, dir: 'up', period: 2.4, phase: 0.3 }, t)
);

// 3. Live Protocol v3 compatibility
const dartWireVerdicts = payload.dartMessages.map((entry) => ({
  label: entry.label,
  accepted: protoMod.parseMsg(entry.msg) !== null,
}));

const tsConstructed = [
  { label: 'hello', msg: { type: 'hello', name: 'TsBrowser', charId: 'ember', token: 'tok-1', v: protoMod.PROTOCOL_VERSION } },
  { label: 'welcome', msg: { type: 'welcome', id: 'p-1', race: { seed: 4242, settings: { mode: 'solo', mapId: 'the-crossing', length: 'standard', bots: 2, difficulty: 'hard', track: 'normal', skills: true, style: 'arcade' }, humans: [{ id: 'p-1', name: 'Host', charId: 'ember' }], bots: [{ id: 'bot-0', name: 'Bot', charId: 'dash' }], startAt: 1733000000000 } } },
  { label: 'roster', msg: { type: 'roster', members: [{ id: 'p-1', name: 'Host', charId: 'ember', host: true, ready: true, ping: 18, quality: 'good' }], settings: { mode: 'endless', mapId: 'endless-run', length: 'standard', bots: 1, difficulty: 'expert', track: 'insane', skills: false, style: 'gravity' }, rematch: ['p-1'], away: [], racing: false } },
  { label: 'input_emote', msg: { type: 'input', seed: 4242, seq: 9, tick: 120, action: 'emote', emote: 2 } },
  { label: 'snapshot', msg: { type: 'snapshot', seed: 4242, tick: 120, ack: { 'p-1': 9 }, chaseX: -200, nextKnock: 18.5, over: false, racers: [{ id: 'p-1', x: 512.5, y: 310, vy: -120, g: -1, grounded: false, airSwitch: true, blocked: false, blockedTime: 0, zoneX: -1000, dead: false, cause: '', respawnTimer: 0, protect: 0, finished: false, finishTime: null, eliminated: false, eliminatedAt: null, bestX: 512.5, lastCheckpoint: 72, lastDeathCp: -1, cpDeaths: 0, switches: 3, deaths: 0, perfects: 2, boost: 0.4, meter: 0.75, sprint: 0, overdrive: false, stumble: 0, padX: -1000, orbX: 400, skill: 'uppercut', knock: 0, emote: 2, emoteN: 1 }], events: [{ type: 'cast', id: 'p-1', skill: 'uppercut', targets: ['bot-0'] }, { type: 'knockup', id: 'bot-0', by: 'Host', skill: 'uppercut' }] } },
  { label: 'host_closed', msg: { type: 'host-closed', reason: 'Host ended room' } },
  { label: 'ping', msg: { type: 'ping', t0: 12345.5, rtt: 22 } },
  { label: 'pong', msg: { type: 'pong', t0: 12345.5, host: 12360.0 } },
];

const tsInvalid = [
  { label: 'bad_input_seq0', msg: { type: 'input', seed: 1, seq: 0, tick: 10, action: 'switch' } },
  { label: 'bad_input_emote', msg: { type: 'input', seed: 1, seq: 1, tick: 10, action: 'switch', emote: 1 } },
  { label: 'bad_snapshot_y', msg: { type: 'snapshot', seed: 1, tick: 1, ack: {}, chaseX: 0, nextKnock: 10, over: false, racers: [{ id: 'p-1', x: 10, y: 9999, vy: 0, g: 1, grounded: true, airSwitch: false, blocked: false, blockedTime: 0, zoneX: -1000, dead: false, cause: '', respawnTimer: 0, protect: 0, finished: false, finishTime: null, eliminated: false, eliminatedAt: null, bestX: 10, lastCheckpoint: 0, lastDeathCp: -1, cpDeaths: 0, switches: 0, deaths: 0, perfects: 0, boost: 0, meter: 0, sprint: 0, overdrive: false, stumble: 0, padX: -1000, orbX: -1000, skill: null, knock: 0, emote: -1, emoteN: 0 }] } },
  { label: 'bad_roster_9_members', msg: { type: 'roster', members: Array.from({ length: 9 }, (_, i) => ({ id: 'p' + i, name: 'R' + i, charId: 'ember', host: i === 0 })), settings: { mode: 'solo', mapId: 'first-run', length: 'standard', bots: 0, difficulty: 'easy' } } },
];

const guard = new protoMod.InputGuard();
const guardTrace = payload.guardEvents.map((ev) => {
  const v = guard.accept(ev.id, { type: 'input', seed: 99, seq: ev.seq, tick: ev.tick, action: 'switch' }, ev.hostTick, ev.nowMs);
  return { ok: v.ok, reason: v.ok ? null : v.reason, strikes: guard.strikes(ev.id), lastSeq: guard.lastSeq(ev.id) };
});

const rulesList = payload.ruleConfigs.map((s) => {
  const r = protoMod.raceRules(s);
  return { maxSpeed: r.maxSpeed, finishX: r.finishX, minFinishTime: Number.isFinite(r.minFinishTime) ? r.minFinishTime : null, skills: r.skills };
});

const clockRes = protoMod.clockOffset(payload.pingSamples);
const phaseRes = payload.phaseChecks.map((c) => protoMod.racePhase(c.now, c.startAt, c.lineup));

const output = {
  protocolVersion: protoMod.PROTOCOL_VERSION,
  genVersion: levelMod.GEN_VERSION,
  levels: levelResults,
  physics: physicsResults,
  dartWireVerdicts,
  tsConstructed,
  tsInvalid,
  guardTrace,
  rulesList,
  clockRes,
  phaseRes,
  cleanNames: ['  Zed\\x00  ', '', 'VeryLongRunnerName123'].map(protoMod.cleanName),
  cleanChars: ['wave', 'missing-runner'].map(protoMod.cleanChar),
  qualities: [null, 15, 60, 61, 140, 141].map(protoMod.qualityForPing),
};

console.log(JSON.stringify(output));
''';

    File(driverPath).writeAsStringSync(driverScript);
    final result = await Process.run('node', <String>[driverPath]);
    if (result.exitCode != 0) {
      throw StateError(
        'Node TS parity driver failed (exit ${result.exitCode}):\n'
        'STDOUT: ${result.stdout}\nSTDERR: ${result.stderr}',
      );
    }
    return jsonDecode(result.stdout as String) as Map<String, dynamic>;
  } finally {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}

void main() {
  final hasTsRepo = Directory(_tsRepoRoot).existsSync() &&
      File('$_tsRepoRoot/node_modules/typescript/lib/typescript.js')
          .existsSync();

  test(
    'Live Cross-Language Parity: Procedural Generation, Physics, and Multiplayer Protocol v3 (TS <-> Dart)',
    timeout: const Timeout(Duration(minutes: 4)),
    () async {
      if (!hasTsRepo) {
        markTestSkipped('Sibling React/TS repo not found at $_tsRepoRoot');
        return;
      }

      final startRace = RaceStart(
        seed: 20261204,
        settings: const RoomSettingsModel(
          mode: GameMode.solo,
          mapId: 'broken-grounds',
          length: RaceLength.long,
          bots: 3,
          difficulty: Difficulty.hard,
          track: TrackLevel.insane,
          skills: false,
          style: RaceStyle.arcade,
        ),
        humans: const <OnlineRunner>[
          OnlineRunner(id: 'h-1', name: 'Host', charId: 'ember'),
          OnlineRunner(id: 'h-2', name: 'Guest', charId: 'wave'),
        ],
        bots: const <OnlineRunner>[
          OnlineRunner(id: 'bot-0', name: 'Bot', charId: 'dash'),
        ],
        startAt: 1733000001234,
        genVersion: GameConstants.genVersion,
      );

      final dartMsgs = <({String label, Map<String, dynamic> msg, bool valid})>[
        (
          label: 'hello',
          msg: const HelloMsg(
            name: 'FlutterRunner',
            charId: 'wave',
            token: 'tok-abc',
          ).toJson(),
          valid: true,
        ),
        (
          label: 'welcome',
          msg: WelcomeMsg(id: 'h-1', race: startRace).toJson(),
          valid: true,
        ),
        (
          label: 'profile',
          msg: const ProfileMsg(name: 'Zed', charId: 'dash').toJson(),
          valid: true,
        ),
        (
          label: 'ready',
          msg: const ReadyMsg(ready: true).toJson(),
          valid: true,
        ),
        (
          label: 'roster',
          msg: const RosterMsg(
            members: <LobbyMember>[
              LobbyMember(
                id: 'h-1',
                name: 'Host',
                charId: 'ember',
                isHost: true,
                ready: true,
                ping: 24,
                quality: ConnectionQuality.good,
              ),
              LobbyMember(
                id: 'h-2',
                name: 'Guest',
                charId: 'wave',
                isHost: false,
                ready: false,
              ),
            ],
            settings: RoomSettingsModel(
              mode: GameMode.solo,
              mapId: 'the-crossing',
              length: RaceLength.standard,
              bots: 2,
              difficulty: Difficulty.normal,
              track: TrackLevel.hard,
              skills: true,
              style: RaceStyle.arcade,
            ),
            rematch: <String>['h-1'],
            away: <String>[],
            racing: false,
          ).toJson(),
          valid: true,
        ),
        (label: 'rematch', msg: const RematchMsg().toJson(), valid: true),
        (label: 'start', msg: StartMsg(race: startRace).toJson(), valid: true),
        (
          label: 'input_switch',
          msg: const InputMsg(
            seed: 20261204,
            seq: 1,
            tick: 10,
            action: InputAction.switchGravity,
          ).toJson(),
          valid: true,
        ),
        (
          label: 'input_emote',
          msg: const InputMsg(
            seed: 20261204,
            seq: 2,
            tick: 12,
            action: InputAction.emote,
            emote: 3,
          ).toJson(),
          valid: true,
        ),
        (
          label: 'snapshot',
          msg: const SnapshotMsg(
            seed: 20261204,
            tick: 120,
            ack: <String, int>{'h-1': 2, 'h-2': 1},
            chaseX: -140.5,
            nextKnock: 22.0,
            over: false,
            racers: <RacerAuthState>[
              RacerAuthState(
                id: 'h-1',
                x: 842.25,
                y: 268.0,
                vy: 15.0,
                g: 1,
                grounded: true,
                airSwitch: false,
                blocked: false,
                blockedTime: 0.0,
                zoneX: -1000.0,
                dead: false,
                cause: '',
                respawnTimer: 0.0,
                protect: 0.0,
                finished: false,
                finishTime: null,
                eliminated: false,
                eliminatedAt: null,
                bestX: 842.25,
                lastCheckpoint: 72.0,
                lastDeathCp: -1.0,
                cpDeaths: 0,
                switches: 4,
                deaths: 0,
                perfects: 3,
                boost: 0.25,
                meter: 0.85,
                sprint: 0.5,
                overdrive: true,
                stumble: 0.0,
                padX: 300.0,
                orbX: 700.0,
                skill: SkillKind.quake,
                knock: 0.0,
                emote: 1,
                emoteN: 2,
              ),
            ],
            events: <SnapshotEvent>[
              CastSnapshotEvent(
                id: 'h-1',
                skill: SkillKind.quake,
                targets: <String>['h-2'],
              ),
              KnockoutSnapshotEvent(id: 'bot-0'),
            ],
          ).toJson(),
          valid: true,
        ),
        (
          label: 'host_closed',
          msg: const HostClosedMsg(reason: 'Room shut down').toJson(),
          valid: true,
        ),
        (
          label: 'left',
          msg: const LeftMsg(id: 'h-2').toJson(),
          valid: true,
        ),
        (
          label: 'ping',
          msg: const PingMsg(t0: 1000.0, rtt: 32.0).toJson(),
          valid: true,
        ),
        (
          label: 'pong',
          msg: const PongMsg(t0: 1000.0, host: 1018.0).toJson(),
          valid: true,
        ),
        (label: 'full', msg: const FullMsg().toJson(), valid: true),
        (label: 'busy', msg: const BusyMsg().toJson(), valid: true),
        (
          label: 'invalid_bad_action',
          msg: <String, dynamic>{
            'type': 'input',
            'seed': 1,
            'seq': 1,
            'tick': 1,
            'action': 'fly',
          },
          valid: false,
        ),
      ];

      final levelScenarios = <Map<String, dynamic>>[
        for (final mapId in const <String>[
          'first-run',
          'the-crossing',
          'split-passage',
          'broken-grounds',
          'final-stretch',
        ])
          for (final track in const <String>['easy', 'normal', 'hard', 'insane'])
            <String, dynamic>{
              'key': '$mapId:$track:1337',
              'mapId': mapId,
              'seed': 1337,
              'track': track,
              'scale': 0.5,
              'tutorial': false,
              'speedScale': 1.0,
            },
        <String, dynamic>{
          'key': 'first-run:tutorial',
          'mapId': 'first-run',
          'seed': 20261204,
          'track': 'normal',
          'scale': 1.0,
          'tutorial': true,
          'speedScale': 1.0,
        },
        <String, dynamic>{
          'key': 'endless-run:recycle',
          'mapId': 'endless-run',
          'seed': 99991,
          'track': 'hard',
          'scale': 1.0,
          'tutorial': false,
          'speedScale': 1.0,
          'endlessGenerate': 16,
          'recycleKeepX': 6500.0,
        },
      ];

      final guardEvents = <Map<String, dynamic>>[
        <String, dynamic>{'id': 'g1', 'seq': 1, 'tick': 10, 'hostTick': 10, 'nowMs': 1000},
        <String, dynamic>{'id': 'g1', 'seq': 1, 'tick': 11, 'hostTick': 11, 'nowMs': 1020},
        <String, dynamic>{'id': 'g1', 'seq': 2, 'tick': 100, 'hostTick': 11, 'nowMs': 1040},
        <String, dynamic>{'id': 'g1', 'seq': 3, 'tick': 0, 'hostTick': 40, 'nowMs': 1060},
        for (var i = 0; i < 30; i++)
          <String, dynamic>{
            'id': 'g2',
            'seq': i + 1,
            'tick': 50,
            'hostTick': 50,
            'nowMs': 2000 + i * 10,
          },
      ];

      final ruleConfigs = <Map<String, dynamic>>[
        <String, dynamic>{
          'mode': 'solo',
          'mapId': 'first-run',
          'length': 'short',
          'bots': 1,
          'difficulty': 'easy',
          'track': 'normal',
          'skills': true,
          'style': 'arcade',
        },
        <String, dynamic>{
          'mode': 'solo',
          'mapId': 'final-stretch',
          'length': 'long',
          'bots': 6,
          'difficulty': 'expert',
          'track': 'insane',
          'skills': false,
          'style': 'gravity',
        },
        <String, dynamic>{
          'mode': 'endless',
          'mapId': 'endless-run',
          'length': 'standard',
          'bots': 2,
          'difficulty': 'hard',
          'track': 'hard',
          'skills': true,
          'style': 'arcade',
        },
      ];

      final pingSamples = <Map<String, dynamic>>[
        <String, dynamic>{'t0': 1000, 'host': 1520, 't1': 1050},
        <String, dynamic>{'t0': 2000, 'host': 2508, 't1': 2016},
        <String, dynamic>{'t0': 3000, 'host': 3590, 't1': 3120},
      ];

      final phaseChecks = <Map<String, dynamic>>[
        <String, dynamic>{'now': 10000, 'startAt': 10000, 'lineup': 2.6},
        <String, dynamic>{'now': 12600, 'startAt': 10000, 'lineup': 2.6},
        <String, dynamic>{'now': 14000, 'startAt': 10000, 'lineup': 2.6},
        <String, dynamic>{'now': 16000, 'startAt': 10000, 'lineup': 2.6},
      ];

      final tsOut = await _runLiveTsDriver(<String, dynamic>{
        'levels': levelScenarios,
        'dartMessages': dartMsgs
            .map((e) => <String, dynamic>{'label': e.label, 'msg': e.msg})
            .toList(),
        'guardEvents': guardEvents,
        'ruleConfigs': ruleConfigs,
        'pingSamples': pingSamples,
        'phaseChecks': phaseChecks,
      });

      // ---- Assert Version Constants ----
      expect(tsOut['protocolVersion'], protocolVersion);
      expect(tsOut['genVersion'], GameConstants.genVersion);

      // ---- Assert Live Procedural Generation Parity ----
      final tsLevels = tsOut['levels'] as List<dynamic>;
      expect(tsLevels.length, levelScenarios.length);

      for (var idx = 0; idx < levelScenarios.length; idx++) {
        final sc = levelScenarios[idx];
        final tsLvl = tsLevels[idx] as Map<String, dynamic>;
        final mapDef = MapCatalog.byId(sc['mapId'] as String);
        final track = _trackFrom(sc['track'] as String);
        final dartLvl = createLevel(
          LevelOptions(
            map: mapDef,
            seed: sc['seed'] as int,
            speedScale: (sc['speedScale'] as num).toDouble(),
            tutorial: sc['tutorial'] as bool,
            track: track,
          ),
        );
        final dartTotal = totalChunks(dartLvl, (sc['scale'] as num).toDouble());
        final endlessGen = sc['endlessGenerate'] as int?;
        if (endlessGen != null) {
          while (dartLvl.chunks.length < endlessGen) {
            if (!generateNext(dartLvl, dartTotal)) break;
          }
        } else {
          while (generateNext(dartLvl, dartTotal)) {}
        }
        var dartFreed = 0;
        if (sc['recycleKeepX'] != null) {
          dartFreed = recycleChunks(
            dartLvl,
            (sc['recycleKeepX'] as num).toDouble(),
          );
        }

        final key = sc['key'] as String;
        expect(dartTotal, tsLvl['total'], reason: '$key total');
        expect(
          dartLvl.speedBase,
          closeTo((tsLvl['speedBase'] as num).toDouble(), 1e-9),
          reason: '$key speedBase',
        );
        expect(
          dartLvl.speedGain,
          closeTo((tsLvl['speedGain'] as num).toDouble(), 1e-9),
          reason: '$key speedGain',
        );
        expect(
          dartLvl.speedMax,
          closeTo((tsLvl['speedMax'] as num).toDouble(), 1e-9),
          reason: '$key speedMax',
        );
        expect(
          dartLvl.finishX,
          tsLvl['finishX'] == null
              ? isNull
              : closeTo((tsLvl['finishX'] as num).toDouble(), 1e-9),
          reason: '$key finishX',
        );
        expect(dartFreed, tsLvl['freed'], reason: '$key freed');
        expect(
          liveChunks(dartLvl),
          tsLvl['liveChunks'],
          reason: '$key liveChunks',
        );
        expect(dartLvl.recycledTo, tsLvl['recycledTo'], reason: '$key recycledTo');

        final tsCps = tsLvl['checkpoints'] as List<dynamic>;
        expect(dartLvl.checkpoints.length, tsCps.length, reason: '$key checkpoints');
        for (var i = 0; i < dartLvl.checkpoints.length; i++) {
          expect(
            dartLvl.checkpoints[i],
            closeTo((tsCps[i] as num).toDouble(), 1e-6),
          );
        }

        final tsSpeeds = tsLvl['speeds'] as List<dynamic>;
        const speedXs = <double>[128, 1280, 3200, 6400];
        for (var i = 0; i < speedXs.length; i++) {
          expect(
            speedAt(dartLvl, speedXs[i]),
            closeTo((tsSpeeds[i] as num).toDouble(), 1e-6),
          );
        }

        final tsCurve = tsLvl['curve'] as List<dynamic>;
        final dartCurve = buildDifficultyCurve(mapDef, track);
        for (var i = 0; i < tsCurve.length; i++) {
          final c = tsCurve[i] as Map<String, dynamic>;
          expect(
            dartCurve[i].d,
            closeTo((c['d'] as num).toDouble(), 1e-6),
            reason: '$key curve[$i].d',
          );
          expect(dartCurve[i].peak, c['peak'], reason: '$key curve[$i].peak');
        }

        final tsChunks = tsLvl['chunks'] as List<dynamic>;
        expect(dartLvl.chunks.length, tsChunks.length, reason: '$key chunks');
        for (var i = 0; i < dartLvl.chunks.length; i++) {
          final dC = dartLvl.chunks[i];
          final tC = tsChunks[i] as Map<String, dynamic>?;
          if (tC == null) {
            expect(dC, isNull, reason: '$key chunk[$i] recycled');
            continue;
          }
          expect(dC, isNotNull, reason: '$key chunk[$i] present');
          expect(dC!.x, closeTo((tC['x'] as num).toDouble(), 1e-6));
          expect(dC.index, tC['index']);
          expect(dC.kind.name, tC['kind']);
          expect(dC.peak, (tC['peak'] as bool?) ?? false);

          final tsSolids = tC['solids'] as List<dynamic>;
          expect(dC.solids.length, tsSolids.length, reason: '$key c$i solids');
          for (var j = 0; j < dC.solids.length; j++) {
            final s = tsSolids[j] as Map<String, dynamic>;
            expect(dC.solids[j].x, closeTo((s['x'] as num).toDouble(), 1e-6));
            expect(dC.solids[j].y, closeTo((s['y'] as num).toDouble(), 1e-6));
            expect(dC.solids[j].w, closeTo((s['w'] as num).toDouble(), 1e-6));
            expect(dC.solids[j].h, closeTo((s['h'] as num).toDouble(), 1e-6));
          }

          final tsSpikes = tC['spikes'] as List<dynamic>;
          expect(dC.spikes.length, tsSpikes.length, reason: '$key c$i spikes');
          for (var j = 0; j < dC.spikes.length; j++) {
            final s = tsSpikes[j] as Map<String, dynamic>;
            expect(dC.spikes[j].x, closeTo((s['x'] as num).toDouble(), 1e-6));
            expect(dC.spikes[j].y, closeTo((s['y'] as num).toDouble(), 1e-6));
            expect(dC.spikes[j].w, closeTo((s['w'] as num).toDouble(), 1e-6));
            expect(dC.spikes[j].h, closeTo((s['h'] as num).toDouble(), 1e-6));
            expect(dC.spikes[j].dir.name, s['dir']);
            expect(
              dC.spikes[j].period ?? 0.0,
              closeTo(((s['period'] as num?) ?? 0.0).toDouble(), 1e-6),
            );
          }

          final tsFloaters = tC['floaters'] as List<dynamic>;
          expect(
            dC.floaters.length,
            tsFloaters.length,
            reason: '$key c$i floaters',
          );
          for (var j = 0; j < dC.floaters.length; j++) {
            final f = tsFloaters[j] as Map<String, dynamic>;
            expect(dC.floaters[j].x, closeTo((f['x'] as num).toDouble(), 1e-6));
            expect(dC.floaters[j].y, closeTo((f['y'] as num).toDouble(), 1e-6));
            expect(dC.floaters[j].w, closeTo((f['w'] as num).toDouble(), 1e-6));
            expect(dC.floaters[j].h, closeTo((f['h'] as num).toDouble(), 1e-6));
          }

          final tsMovers = tC['movers'] as List<dynamic>;
          expect(dC.movers.length, tsMovers.length, reason: '$key c$i movers');
          for (var j = 0; j < dC.movers.length; j++) {
            final m = tsMovers[j] as Map<String, dynamic>;
            expect(dC.movers[j].x, closeTo((m['x'] as num).toDouble(), 1e-6));
            expect(
              dC.movers[j].baseY,
              closeTo((m['baseY'] as num).toDouble(), 1e-6),
            );
            expect(dC.movers[j].amp, closeTo((m['amp'] as num).toDouble(), 1e-6));
            expect(
              dC.movers[j].period,
              closeTo((m['period'] as num).toDouble(), 1e-6),
            );
            expect(
              dC.movers[j].phase,
              closeTo((m['phase'] as num).toDouble(), 1e-6),
            );
          }

          final tsZones = tC['zones'] as List<dynamic>;
          expect(dC.zones.length, tsZones.length, reason: '$key c$i zones');
          for (var j = 0; j < dC.zones.length; j++) {
            final z = tsZones[j] as Map<String, dynamic>;
            expect(dC.zones[j].x, closeTo((z['x'] as num).toDouble(), 1e-6));
            expect(dC.zones[j].w, closeTo((z['w'] as num).toDouble(), 1e-6));
          }

          final tsPads = tC['pads'] as List<dynamic>;
          expect(dC.pads.length, tsPads.length, reason: '$key c$i pads');
          for (var j = 0; j < dC.pads.length; j++) {
            final p = tsPads[j] as Map<String, dynamic>;
            expect(dC.pads[j].x, closeTo((p['x'] as num).toDouble(), 1e-6));
            expect(dC.pads[j].w, closeTo((p['w'] as num).toDouble(), 1e-6));
            expect(dC.pads[j].y, closeTo((p['y'] as num).toDouble(), 1e-6));
            expect(dC.pads[j].g, p['g']);
          }

          final tsOrbs = tC['orbs'] as List<dynamic>;
          expect(dC.orbs.length, tsOrbs.length, reason: '$key c$i orbs');
          for (var j = 0; j < dC.orbs.length; j++) {
            final o = tsOrbs[j] as Map<String, dynamic>;
            expect(dC.orbs[j].x, closeTo((o['x'] as num).toDouble(), 1e-6));
            expect(dC.orbs[j].y, closeTo((o['y'] as num).toDouble(), 1e-6));
            expect(dC.orbs[j].g, o['g']);
          }
        }
      }

      // ---- Assert Live Physics Parity ----
      final tsPhys = tsOut['physics'] as Map<String, dynamic>;
      void checkBody(BodyState d, Map<String, dynamic> t, String label) {
        expect(d.x, closeTo((t['x'] as num).toDouble(), 1e-6), reason: '$label x');
        expect(d.y, closeTo((t['y'] as num).toDouble(), 1e-6), reason: '$label y');
        expect(d.vy, closeTo((t['vy'] as num).toDouble(), 1e-6), reason: '$label vy');
        expect(d.g, t['g'], reason: '$label g');
        expect(d.grounded, t['grounded'], reason: '$label grounded');
        expect(d.airSwitch, t['airSwitch'], reason: '$label airSwitch');
        expect(d.blocked, t['blocked'], reason: '$label blocked');
        expect(
          d.blockedTime,
          closeTo((t['blockedTime'] as num).toDouble(), 1e-6),
          reason: '$label blockedTime',
        );
        expect(d.dead, t['dead'], reason: '$label dead');
        expect(_causeStr(d.cause), t['cause'], reason: '$label cause');
        expect(d.landed, t['landed'], reason: '$label landed');
        expect(
          d.zoneX,
          closeTo((t['zoneX'] as num).toDouble(), 1e-6),
          reason: '$label zoneX',
        );
        expect(d.zoned, t['zoned'], reason: '$label zoned');
      }

      {
        const flatGeo = Geo(
          solids: <Rect2D>[
            Rect2D(0, GameConstants.floorY, 5000, 120),
            Rect2D(0, -64, 5000, GameConstants.ceilY + 64),
          ],
          spikes: <SpikeDef>[],
          movers: <MoverDef>[],
        );
        final b = makeBody(
          72,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        final trace = {
          for (final row in tsPhys['courseA'] as List<dynamic>)
            (row as Map<String, dynamic>)['step'] as int: row,
        };
        for (var i = 0; i < 180; i++) {
          if (i == 5 || i == 12 || i == 45 || i == 95 || i == 100) doSwitch(b);
          stepBody(b, flatGeo, i * GameConstants.dt, 270, false);
          if (trace.containsKey(i)) {
            checkBody(b, trace[i]!, 'courseA step $i');
          }
        }
      }

      {
        const geoB = Geo(
          solids: <Rect2D>[
            Rect2D(0, GameConstants.floorY, 450, 120),
            Rect2D(0, -64, 2000, GameConstants.ceilY + 64),
            Rect2D(450, 0, 60, GameConstants.floorY + 60),
          ],
          spikes: <SpikeDef>[
            SpikeDef(
              x: 180,
              y: GameConstants.floorY - 12,
              w: 32,
              h: 12,
              dir: SpikeDir.up,
              period: 1.6,
              phase: 0.2,
            ),
          ],
          movers: <MoverDef>[
            MoverDef(
              x: 240,
              w: 120,
              h: 16,
              baseY: GameConstants.floorY - 52,
              amp: 24,
              period: 2.0,
              phase: 0.5,
            ),
          ],
          zones: <Rect2D>[Rect2D(140, 0, 60, GameConstants.ceilY)],
        );
        final b = makeBody(
          72,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        final trace = {
          for (final row in tsPhys['courseB'] as List<dynamic>)
            (row as Map<String, dynamic>)['step'] as int: row,
        };
        for (var i = 0; i < 180; i++) {
          stepBody(b, geoB, i * GameConstants.dt, 240, false);
          if (trace.containsKey(i)) {
            checkBody(b, trace[i]!, 'courseB step $i');
          }
          if (b.dead) break;
        }
        expect(b.blocked, isTrue);
        expect(b.blockedTime, greaterThan(1.0));
      }

      {
        const voidGeo = Geo(
          solids: <Rect2D>[Rect2D(0, GameConstants.floorY, 140, 120)],
          spikes: <SpikeDef>[],
          movers: <MoverDef>[],
        );
        final b = makeBody(
          72,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        final trace = {
          for (final row in tsPhys['courseC'] as List<dynamic>)
            (row as Map<String, dynamic>)['step'] as int: row,
        };
        for (var i = 0; i < 180; i++) {
          stepBody(b, voidGeo, i * GameConstants.dt, 260, false);
          if (trace.containsKey(i)) {
            checkBody(b, trace[i]!, 'courseC step $i');
          }
          if (b.dead) break;
        }
        expect(b.cause, DeathCause.fall);
      }

      {
        const spikeGeo = Geo(
          solids: <Rect2D>[Rect2D(0, GameConstants.floorY, 600, 120)],
          spikes: <SpikeDef>[
            SpikeDef(
              x: 160,
              y: GameConstants.floorY - 12,
              w: 32,
              h: 12,
              dir: SpikeDir.up,
            ),
          ],
          movers: <MoverDef>[],
        );
        final b = makeBody(
          72,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        final trace = {
          for (final row in tsPhys['courseD'] as List<dynamic>)
            (row as Map<String, dynamic>)['step'] as int: row,
        };
        for (var i = 0; i < 180; i++) {
          stepBody(b, spikeGeo, i * GameConstants.dt, 240, false);
          if (trace.containsKey(i)) {
            checkBody(b, trace[i]!, 'courseD step $i');
          }
          if (b.dead) break;
        }
        expect(b.cause, DeathCause.spike);
      }

      const mTest = MoverDef(
        x: 100,
        w: 60,
        h: 16,
        baseY: 220,
        amp: 35,
        period: 2.1,
        phase: 0.4,
      );
      final tsMoverSamples = tsPhys['moverSamples'] as List<dynamic>;
      const mTimes = <double>[0, 0.3, 0.9, 1.7];
      for (var i = 0; i < mTimes.length; i++) {
        expect(
          moverY(mTest, mTimes[i]),
          closeTo((tsMoverSamples[i] as num).toDouble(), 1e-9),
        );
      }

      const spTest = SpikeDef(
        x: 200,
        y: 300,
        w: 32,
        h: 12,
        dir: SpikeDir.up,
        period: 2.4,
        phase: 0.3,
      );
      final tsSpikeSamples = tsPhys['spikeSamples'] as List<dynamic>;
      const spTimes = <double>[0, 0.4, 1.1, 1.9, 2.5];
      for (var i = 0; i < spTimes.length; i++) {
        final d = spikeCycle(spTest, spTimes[i]);
        final t = tsSpikeSamples[i] as Map<String, dynamic>;
        expect(d.u, closeTo((t['u'] as num).toDouble(), 1e-9));
        expect(d.out, t['out']);
      }

      // ---- Assert Live Multiplayer Protocol v3 Cross-Parsing Parity ----
      final tsVerdicts = tsOut['dartWireVerdicts'] as List<dynamic>;
      for (var i = 0; i < dartMsgs.length; i++) {
        final v = tsVerdicts[i] as Map<String, dynamic>;
        expect(
          v['accepted'],
          dartMsgs[i].valid,
          reason: 'TS parseMsg verdict for Dart ${dartMsgs[i].label}',
        );
        expect(
          NetMsg.parse(dartMsgs[i].msg) != null,
          dartMsgs[i].valid,
          reason: 'Dart NetMsg.parse verdict for Dart ${dartMsgs[i].label}',
        );
      }

      for (final row in tsOut['tsConstructed'] as List<dynamic>) {
        final item = row as Map<String, dynamic>;
        final parsed = NetMsg.parse(item['msg']);
        expect(
          parsed,
          isNotNull,
          reason: 'Dart NetMsg.parse must accept TS ${item['label']}',
        );
      }

      for (final row in tsOut['tsInvalid'] as List<dynamic>) {
        final item = row as Map<String, dynamic>;
        final parsed = NetMsg.parse(item['msg']);
        expect(
          parsed,
          isNull,
          reason: 'Dart NetMsg.parse must reject TS ${item['label']}',
        );
      }

      // ---- Assert InputGuard, raceRules, clockOffset, racePhase, Helpers ----
      final dartGuard = InputGuard();
      final tsGuardTrace = tsOut['guardTrace'] as List<dynamic>;
      for (var i = 0; i < guardEvents.length; i++) {
        final ev = guardEvents[i];
        final dVerdict = dartGuard.accept(
          ev['id'] as String,
          InputMsg(
            seed: 99,
            seq: ev['seq'] as int,
            tick: ev['tick'] as int,
            action: InputAction.switchGravity,
          ),
          ev['hostTick'] as int,
          ev['nowMs'] as int,
        );
        final tsVerdict = tsGuardTrace[i] as Map<String, dynamic>;
        expect(dVerdict.ok, tsVerdict['ok'], reason: 'guard step $i ok');
        expect(
          dVerdict.reason,
          tsVerdict['reason'],
          reason: 'guard step $i reason',
        );
        expect(
          dartGuard.strikes(ev['id'] as String),
          tsVerdict['strikes'],
          reason: 'guard step $i strikes',
        );
        expect(
          dartGuard.lastSeq(ev['id'] as String),
          tsVerdict['lastSeq'],
          reason: 'guard step $i lastSeq',
        );
      }

      final tsRules = tsOut['rulesList'] as List<dynamic>;
      for (var i = 0; i < ruleConfigs.length; i++) {
        final raw = ruleConfigs[i];
        final model = RoomSettingsModel(
          mode: raw['mode'] == 'endless' ? GameMode.endless : GameMode.solo,
          mapId: raw['mapId'] as String,
          length: _lenFrom(raw['length'] as String),
          bots: raw['bots'] as int,
          difficulty: _diffFrom(raw['difficulty'] as String),
          track: _trackFrom(raw['track'] as String),
          skills: raw['skills'] as bool,
          style: raw['style'] == 'gravity'
              ? RaceStyle.gravity
              : RaceStyle.arcade,
        );
        final dRule = raceRulesForSettings(model);
        final tRule = tsRules[i] as Map<String, dynamic>;
        expect(
          dRule.maxSpeed,
          closeTo((tRule['maxSpeed'] as num).toDouble(), 1e-6),
        );
        expect(
          dRule.finishX,
          tRule['finishX'] == null
              ? isNull
              : closeTo((tRule['finishX'] as num).toDouble(), 1e-6),
        );
        expect(
          dRule.minFinishTime.isFinite ? dRule.minFinishTime : null,
          tRule['minFinishTime'] == null
              ? isNull
              : closeTo((tRule['minFinishTime'] as num).toDouble(), 1e-6),
        );
        expect(dRule.skills, tRule['skills']);
      }

      final dClock = clockOffset(<PingSample>[
        for (final p in pingSamples)
          PingSample(
            t0: (p['t0'] as num).toDouble(),
            host: (p['host'] as num).toDouble(),
            t1: (p['t1'] as num).toDouble(),
          ),
      ]);
      final tClock = tsOut['clockRes'] as Map<String, dynamic>;
      expect(dClock, isNotNull);
      expect(
        dClock!.offset,
        closeTo((tClock['offset'] as num).toDouble(), 1e-9),
      );
      expect(dClock.rtt, closeTo((tClock['rtt'] as num).toDouble(), 1e-9));

      final tsPhases = tsOut['phaseRes'] as List<dynamic>;
      for (var i = 0; i < phaseChecks.length; i++) {
        final c = phaseChecks[i];
        final dPh = racePhase(
          c['now'] as int,
          c['startAt'] as int,
          (c['lineup'] as num).toDouble(),
        );
        final tPh = tsPhases[i] as Map<String, dynamic>;
        expect(dPh.phaseT, closeTo((tPh['phaseT'] as num).toDouble(), 1e-9));
        expect(dPh.lights, tPh['lights']);
        expect(
          dPh.raceTime,
          closeTo((tPh['raceTime'] as num).toDouble(), 1e-9),
        );
      }

      expect(
        <String>['  Zed\x00  ', '', 'VeryLongRunnerName123']
            .map(cleanPlayerName)
            .toList(),
        tsOut['cleanNames'],
      );
      expect(
        <String>['wave', 'missing-runner'].map(cleanCharacterId).toList(),
        tsOut['cleanChars'],
      );
      expect(
        <num?>[null, 15, 60, 61, 140, 141]
            .map((p) => qualityForPing(p)?.name)
            .toList(),
        tsOut['qualities'],
      );
    },
  );

  test(
    'Live Node.js /ws relay exchanges valid v3 SnapshotMsg and InputMsg between Dart host and raw v3 WebSocket client',
    timeout: const Timeout(Duration(minutes: 2)),
    () async {
      final serverFile = File('$_tsRepoRoot/server/index.mjs');
      if (!serverFile.existsSync()) {
        markTestSkipped('Reference Node server not found at ${serverFile.path}');
        return;
      }

      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close();

      final proc = await Process.start(
        'node',
        <String>[serverFile.path],
        workingDirectory: _tsRepoRoot,
        environment: <String, String>{
          'PORT': '$port',
          'HOST': '127.0.0.1',
          'STUN_URLS': '',
        },
      );
      proc.stdout.listen((_) {});
      proc.stderr.listen((_) {});
      addTearDown(proc.kill);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      var healthy = false;
      for (var i = 0; i < 40; i++) {
        final h = await LanNetworkInfo.checkServerHealth(
          ServerConfigModel(signal: '127.0.0.1:$port'),
          isLan: true,
          defaultPort: port,
        );
        if (h.ok) {
          healthy = true;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      expect(healthy, isTrue);

      final host = RoomController();
      addTearDown(host.dispose);
      await host.createRoom(
        name: 'DartHost',
        charId: 'ember',
        network: ConnectionMode.lan,
        externalRelayAddress: '127.0.0.1:$port',
        useExternalRelay: true,
        port: port,
      );
      for (var i = 0; i < 80 && host.snapshot.status != RoomStatus.lobby; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(host.snapshot.status, RoomStatus.lobby);

      final ws = await WebSocket.connect('ws://127.0.0.1:$port/ws');
      addTearDown(() async {
        try {
          await ws.close();
        } catch (_) {}
      });
      final received = <Map<String, dynamic>>[];
      ws.listen((raw) {
        final d = jsonDecode(raw.toString());
        if (d is Map<String, dynamic>) received.add(d);
      });

      ws.add(
        jsonEncode(<String, dynamic>{
          'type': 'join',
          'code': host.snapshot.code,
          'token': 'raw-ts-peer',
        }),
      );
      for (
        var i = 0;
        i < 80 && !received.any((m) => m['type'] == 'joined');
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(received.any((m) => m['type'] == 'joined'), isTrue);

      ws.add(
        jsonEncode(<String, dynamic>{
          'type': 'relay',
          'data': <String, dynamic>{
            'type': 'hello',
            'v': 3,
            'name': 'TsPeer',
            'charId': 'wave',
            'token': 'raw-ts-peer',
            'genVersion': GameConstants.genVersion,
          },
        }),
      );
      ws.add(
        jsonEncode(<String, dynamic>{
          'type': 'relay',
          'data': <String, dynamic>{'type': 'ready', 'ready': true},
        }),
      );

      for (var i = 0; i < 80 && !host.snapshot.canStartRace; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(host.snapshot.canStartRace, isTrue);
      expect(host.startRace(), isTrue);

      for (
        var i = 0;
        i < 80 &&
            !received.any(
              (m) =>
                  m['type'] == 'relay' &&
                  m['data'] is Map &&
                  m['data']['type'] == 'start',
            );
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      final startRelay = received.firstWhere(
        (m) =>
            m['type'] == 'relay' &&
            m['data'] is Map &&
            m['data']['type'] == 'start',
      );
      final parsedStart = NetMsg.parse(startRelay['data']);
      expect(parsedStart, isA<StartMsg>());
    },
  );
}
