enum GameMode {
  solo('Solo'),
  practice('Practice'),
  endless('Endless'),
  tournament('Tournament'),
  tutorial('Tutorial'),
  online('Online');

  const GameMode(this.label);
  final String label;
}

enum RuleSet { classic, elimination, knockout, chase }

enum RaceStyle {
  arcade(
    'Arcade',
    'Sprint meter, boost pads, slipstream, perfect-flip boosts and knock-up orbs.',
  ),
  gravity(
    'Classic Gravity',
    'Run, flip, survive. No sprint, pads, bumps or skills: every runner is exactly as fast.',
  );

  const RaceStyle(this.label, this.text);
  final String label;
  final String text;
}

enum RaceLength {
  short(0.5, 'Short'),
  standard(1.0, 'Standard'),
  long(1.5, 'Long');

  const RaceLength(this.scale, this.label);
  final double scale;
  final String label;
}

enum Difficulty {
  easy('Easy'),
  normal('Normal'),
  hard('Hard'),
  expert('Expert');

  const Difficulty(this.label);
  final String label;
}

enum TrackLevel {
  easy('Easy'),
  normal('Normal'),
  hard('Hard'),
  insane('Insane');

  const TrackLevel(this.label);
  final String label;
}

enum MapStyle { concrete, rust, stone, ruins, steel, violet }

enum FxKind { fire, wind, leaf, spark, mist, momentum, heart, water }

enum FeatureKind {
  floorGap,
  ceilGap,
  floorSpikes,
  ceilSpikes,
  floorStep,
  ceilStep,
  pillar,
  hang,
  island,
  spikedIsland,
  mover,
  narrow,
  spikeWall,
  flipZone,
  popSpikes,
}

enum SkillKind {
  uppercut('Uppercut', 'Launches the nearest runner ahead'),
  quake('Quake', 'Launches every runner close to you');

  const SkillKind(this.name, this.text);
  final String name;
  final String text;

  String get wire => this == SkillKind.quake ? 'quake' : 'uppercut';
}

enum AnimName {
  idle,
  ready,
  run,
  switchGravity,
  fall,
  land,
  hit,
  eliminate,
  respawn,
  victory,
}

enum RunnerPose {
  run,
  idle,
  ready,
  flip,
  fall,
  land,
  dead,
  victory,
  hit,
  respawn,
}

enum TitleStage { splash, title }

enum Quality { high, medium, low }

enum ControlAction {
  flip('Flip gravity'),
  sprint('Sprint'),
  skill('Skill');

  const ControlAction(this.label);
  final String label;
}

enum RacePhase { lineup, countdown, racing, over }

/// Per-racer lifecycle — independent of overall race completion.
enum RacerLifecycle {
  racing,
  respawning,
  finished,
  eliminated,
  disconnected,
}

/// Authoritative match phase (spectator is a local view, not a match phase).
enum RaceMatchState { countdown, running, completed }

enum LobbyView { menu, host, join, connecting, lobbyHost, lobbyGuest, error }

enum ConnectionMode {
  internet(
    'Online · WSS',
    'Play over HTTPS / WSS through a LUTANGAI online server.',
  ),
  lan(
    'LAN · Wi-Fi / Hotspot',
    'Host natively on this device or enter the host IPv4 address & port. Zero internet needed.',
  );

  const ConnectionMode(this.label, this.description);
  final String label;
  final String description;
}

enum ConnectionQuality { good, fair, poor }

enum AppScreen {
  splash,
  loading,
  title,
  mainMenu,
  profile,
  characterSelect,
  mapSelect,
  soloSetup,
  practiceSetup,
  endlessSetup,
  tournamentSetup,
  multiplayerMenu,
  hostGame,
  joinGame,
  multiplayerLobby,
  connectionError,
  raceIntro,
  raceCountdown,
  raceHud,
  pauseMenu,
  spectator,
  victory,
  results,
  leaderboards,
  settings,
  tutorial,
  credits,
}
