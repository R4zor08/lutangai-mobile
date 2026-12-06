import "package:flutter_test/flutter_test.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:lutangai/config/game_constants.dart";
import "package:lutangai/game/race_controller.dart";
import "package:lutangai/models/enums.dart";
import "package:lutangai/models/race_config_model.dart";
import "package:lutangai/models/race_ui_models.dart";
import "package:lutangai/providers/app_providers.dart";
import "package:lutangai/services/storage_service.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("solo finish records ghost + bestTime and survives restart", () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await StorageService.create();
    RaceSummary? captured;
    final c = RaceController(
      config: const RaceConfig(
        mode: GameMode.solo,
        mapId: "first-run",
        length: RaceLength.standard,
        track: TrackLevel.normal,
        aiCount: 1,
        characterId: "wave",
        nickname: "Tester",
      ),
      seed: 42,
      quality: Quality.low,
      initialPhaseOverride: RacePhase.racing,
      initialLightsOverride: 4,
      onOver: (s) => captured = s,
    );
    c.started = true;
    c.race.running = true;
    final finish = c.level.finishX!;
    // Run a bit so samples accumulate
    for (var i = 0; i < 90; i++) {
      c.update(GameConstants.dt);
    }
    c.race.player.body.x = finish - 1;
    c.race.player.body.y = GameConstants.floorY - GameConstants.runnerH;
    c.race.player.body.grounded = true;
    for (var i = 0; i < 30; i++) {
      c.update(GameConstants.dt);
      if (c.race.player.finished) break;
    }
    expect(c.race.player.finished, isTrue);
    // Finish AI so race.over
    c.race.racers[1].body.x = finish - 1;
    c.race.racers[1].body.y = GameConstants.floorY - GameConstants.runnerH;
    c.race.racers[1].body.grounded = true;
    c.race.racers[1].body.dead = false;
    for (var i = 0; i < 200; i++) {
      c.update(GameConstants.dt);
      if (captured != null) break;
    }
    // ignore: avoid_print
    print("over=${c.race.over} samples=${c.samples.length} captured=${captured != null} capSamples=${captured?.samples?.length} reported wait");
    expect(captured, isNotNull, reason: "onOver must fire");
    expect(captured!.samples, isNotNull);
    expect(captured!.samples!.isNotEmpty, isTrue);

    final container = ProviderContainer(overrides: [
      storageServiceProvider.overrideWithValue(storage),
    ]);
    addTearDown(container.dispose);
    await container.read(raceSessionProvider.notifier).recordRaceSummary(captured!);
    final p1 = container.read(profileProvider);
    final g1 = p1.ghostFor("first-run", RaceLength.standard, TrackLevel.normal);
    final pb1 = p1.personalBestFor(
      "first-run",
      RaceLength.standard,
      TrackLevel.normal,
    );
    expect(g1, isNotNull);
    expect(pb1, isNotNull, reason: "personal best must be recorded on finish");
    expect(p1.bestTimes["first-run:standard:normal"], isNotNull);
    expect(pb1!.charId, "wave");
    expect(pb1.nickname, isNotEmpty);

    // Cold restart: reload from SharedPreferences only.
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.profile: storage.getString(StorageKeys.profile)!,
    });
    final storage2 = await StorageService.create();
    final container2 = ProviderContainer(overrides: [
      storageServiceProvider.overrideWithValue(storage2),
    ]);
    addTearDown(container2.dispose);
    final p2 = container2.read(profileProvider);
    final g2 = p2.ghostFor("first-run", RaceLength.standard, TrackLevel.normal);
    final pb2 = p2.personalBestFor(
      "first-run",
      RaceLength.standard,
      TrackLevel.normal,
    );
    expect(g2, isNotNull, reason: "ghost must survive restart");
    expect(pb2, isNotNull, reason: "personal best must survive restart");
    expect(pb2!.time, closeTo(pb1.time, 1e-9));
    expect(p2.stats.races, greaterThan(0));
    c.dispose();
  });

  test("eliminated / unfinished player does not create a personal best", () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await StorageService.create();
    final container = ProviderContainer(overrides: [
      storageServiceProvider.overrideWithValue(storage),
    ]);
    addTearDown(container.dispose);

    await container.read(profileProvider.notifier).recordMatchResult(
          const RaceSummary(
            standings: <StandingRow>[
              StandingRow(
                id: "p1",
                name: "Tester",
                charId: "wave",
                isPlayer: true,
                isAi: false,
                position: 2,
                finished: false,
                finishTime: 0,
                eliminated: true,
                distance: 400,
                switches: 2,
                deaths: 3,
                perfects: 0,
              ),
              StandingRow(
                id: "ai1",
                name: "AI",
                charId: "ember",
                isPlayer: false,
                isAi: true,
                position: 1,
                finished: true,
                finishTime: 40,
                eliminated: false,
                distance: 2400,
                switches: 10,
                deaths: 0,
                perfects: 3,
              ),
            ],
            mapId: "first-run",
            mode: GameMode.solo,
            time: 40,
            seed: 1,
            length: RaceLength.short,
            track: TrackLevel.normal,
            rules: RuleSet.classic,
            perfects: 0,
          ),
          isDaily: false,
          cupWon: false,
        );

    final p = container.read(profileProvider);
    expect(p.stats.races, 1);
    expect(
      p.personalBestFor("first-run", RaceLength.short, TrackLevel.normal),
      isNull,
      reason: "eliminated racers must not get a timed board row",
    );
  });

  test("tournament and online finishes record personal bests once", () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await StorageService.create();
    final container = ProviderContainer(overrides: [
      storageServiceProvider.overrideWithValue(storage),
    ]);
    addTearDown(container.dispose);

    RaceSummary summary({
      required GameMode mode,
      required double time,
      required String mapId,
    }) =>
        RaceSummary(
          standings: <StandingRow>[
            StandingRow(
              id: "p1",
              name: "CupRunner",
              charId: "mist",
              isPlayer: true,
              isAi: false,
              position: 1,
              finished: true,
              finishTime: time,
              eliminated: false,
              distance: 2000,
              switches: 8,
              deaths: 0,
              perfects: 4,
            ),
          ],
          mapId: mapId,
          mode: mode,
          time: time,
          seed: 7,
          length: RaceLength.short,
          track: TrackLevel.hard,
          rules: RuleSet.classic,
          perfects: 4,
        );

    final notifier = container.read(profileProvider.notifier);
    await notifier.recordMatchResult(
      summary(mode: GameMode.tournament, time: 55.5, mapId: "the-crossing"),
      isDaily: false,
      cupWon: false,
    );
    // Same race again with a worse time — must not overwrite.
    await notifier.recordMatchResult(
      summary(mode: GameMode.tournament, time: 60.0, mapId: "the-crossing"),
      isDaily: false,
      cupWon: false,
    );
    await notifier.recordMatchResult(
      summary(mode: GameMode.online, time: 48.2, mapId: "split-passage"),
      isDaily: false,
      cupWon: false,
    );

    final p = container.read(profileProvider);
    final cupPb = p.personalBestFor(
      "the-crossing",
      RaceLength.short,
      TrackLevel.hard,
    );
    final onlinePb = p.personalBestFor(
      "split-passage",
      RaceLength.short,
      TrackLevel.hard,
    );
    expect(cupPb, isNotNull);
    expect(cupPb!.time, closeTo(55.5, 1e-9));
    expect(cupPb.mode, GameMode.tournament.name);
    expect(onlinePb, isNotNull);
    expect(onlinePb!.charId, "mist");

    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.profile: storage.getString(StorageKeys.profile)!,
    });
    final cold = await StorageService.create();
    final reloaded = cold.loadProfile();
    expect(
      reloaded
          .personalBestFor("the-crossing", RaceLength.short, TrackLevel.hard)!
          .time,
      closeTo(55.5, 1e-9),
    );
    expect(
      reloaded.personalBestFor(
        "split-passage",
        RaceLength.short,
        TrackLevel.hard,
      ),
      isNotNull,
    );
  });
}
