import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/profile_model.dart';
import '../providers/app_providers.dart';
import '../utilities/formatters.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/map_thumb.dart';
import '../widgets/runner_sprite.dart';

/// Leaderboards screen ported from `v9qmJq9j2GFkVwS2TPt9aT.frame/index.tsx`.
class LeaderboardsScreen extends ConsumerStatefulWidget {
  const LeaderboardsScreen({super.key});

  @override
  ConsumerState<LeaderboardsScreen> createState() => _LeaderboardsScreenState();
}

class _LeaderboardsScreenState extends ConsumerState<LeaderboardsScreen> {
  TrackLevel _track = TrackLevel.normal;
  RaceLength _length = RaceLength.standard;
  bool _sampleMode = false;

  static const Map<String, ({double time, String charId})> _sampleTimes =
      <String, ({double time, String charId})>{
        'first-run': (time: 52.41, charId: 'ember'),
        'the-crossing': (time: 84.62, charId: 'dash'),
        'split-passage': (time: 101.08, charId: 'ember'),
        'broken-grounds': (time: 127.90, charId: 'mist'),
      };

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final short = isShortLandscape(context);

    final rows = MapCatalog.raceMaps
        .map((m) {
          double? time;
          String? charId;
          if (!_sampleMode) {
            // Prefer lightweight personal bests (always saved on finish), then
            // fall back to ghost payloads / legacy bestTimes.
            final pb = profile.personalBestFor(m.id, _length, _track);
            final g = profile.ghostFor(m.id, _length, _track);
            final legacy =
                profile.bestTimes[PlayerProfile.bestKey(m.id, _length, _track)];
            if (pb != null) {
              time = pb.time;
              charId = pb.charId;
            } else if (g != null) {
              time = g.time;
              charId = g.charId;
            } else if (legacy != null) {
              time = legacy;
              charId = profile.charId;
            }
          } else if (_sampleTimes.containsKey(m.id)) {
            final s = _sampleTimes[m.id]!;
            final trackScale = _track == TrackLevel.easy
                ? 1.06
                : _track == TrackLevel.hard
                ? 0.95
                : _track == TrackLevel.insane
                ? 0.90
                : 1.0;
            time = s.time * _length.scale * trackScale;
            charId = s.charId;
          }
          return (map: m, time: time, charId: charId);
        })
        .toList(growable: false);

    final setCount = rows.where((r) => r.time != null).length;
    final stats = _sampleMode
        ? const PlayerStats(
            races: 48,
            wins: 9,
            bestEndless: 1834,
            perfects: 212,
            cupWins: 1,
            podiums: 21,
          )
        : profile.stats;
    final dailyBest = _sampleMode
        ? 91.27
        : (profile.daily.date == ProfileCatalog.todayIso()
              ? profile.daily.best
              : null);

    return Scaffold(
      backgroundColor: LutangaiColors.bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // Header
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: short ? 14 : 24,
                vertical: short ? 8 : 12,
              ),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: LutangaiColors.surface),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      InkWell(
                        onTap: () {
                          ref.read(audioServiceProvider).playSfx('click');
                          ref
                              .read(navigationProvider.notifier)
                              .goTo(AppScreen.mainMenu);
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          color: LutangaiColors.surface,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.arrow_back,
                            size: 20,
                            color: LutangaiColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'LEADERBOARDS',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: LutangaiFonts.display,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            color: LutangaiColors.text,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _sampleMode = !_sampleMode),
                        child: Text(
                          _sampleMode ? 'Device' : 'Sample',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SegmentedBar<TrackLevel>(
                    value: _track,
                    compact: short,
                    options: const <({TrackLevel value, String label})>[
                      (value: TrackLevel.easy, label: 'Easy'),
                      (value: TrackLevel.normal, label: 'Norm'),
                      (value: TrackLevel.hard, label: 'Hard'),
                      (value: TrackLevel.insane, label: 'Insane'),
                    ],
                    onChanged: (t) => setState(() => _track = t),
                  ),
                  const SizedBox(height: 6),
                  SegmentedBar<RaceLength>(
                    value: _length,
                    compact: short,
                    options: const <({RaceLength value, String label})>[
                      (value: RaceLength.short, label: 'Short'),
                      (value: RaceLength.standard, label: 'Std'),
                      (value: RaceLength.long, label: 'Long'),
                    ],
                    onChanged: (l) => setState(() => _length = l),
                  ),
                ],
              ),
            ),

            // Body: 5 map rows + Records sidebar
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    flex: 7,
                    child: ListView(
                      padding: EdgeInsets.all(short ? 14 : 24),
                      children: <Widget>[
                        Text(
                          setCount == 0
                              ? 'No times yet on this track and length. Finish a solo race to set one.'
                              : '$setCount of ${rows.length} maps have a time on ${_track.label} · ${_length.label}.',
                          style: const TextStyle(
                            fontFamily: LutangaiFonts.sans,
                            fontSize: 13,
                            color: LutangaiColors.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final r in rows)
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: LutangaiColors.surface,
                                ),
                              ),
                            ),
                            child: Row(
                              children: <Widget>[
                                SizedBox(
                                  width: short ? 76 : 104,
                                  height: short ? 43 : 58,
                                  child: MapThumb(mapId: r.map.id),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        r.map.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: LutangaiFonts.display,
                                          fontSize: short ? 16 : 22,
                                          fontWeight: FontWeight.w900,
                                          fontStyle: FontStyle.italic,
                                          color: LutangaiColors.text,
                                        ),
                                      ),
                                      Text(
                                        '${r.map.num} · ${r.map.difficultyLabel}',
                                        style: const TextStyle(
                                          fontFamily: LutangaiFonts.sans,
                                          fontSize: 12,
                                          color: LutangaiColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (r.charId != null) ...<Widget>[
                                  RunnerSprite(
                                    charId: r.charId!,
                                    pose: RunnerPose.idle,
                                    scale: short ? 1.1 : 1.4,
                                    animate: false,
                                  ),
                                  if (!short) ...<Widget>[
                                    const SizedBox(width: 6),
                                    Text(
                                      CharacterCatalog.byId(r.charId!).name,
                                      style: TextStyle(
                                        fontFamily: LutangaiFonts.display,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        fontStyle: FontStyle.italic,
                                        color: CharacterCatalog.byId(r.charId!)
                                            .color,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 12),
                                ],
                                Text(
                                  r.time == null
                                      ? '—'
                                      : formatRaceTime(r.time!),
                                  style: TextStyle(
                                    fontFamily: LutangaiFonts.mono,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: r.time == null
                                        ? LutangaiColors.muted
                                        : LutangaiColors.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    width: short ? 168 : 280,
                    padding: EdgeInsets.all(short ? 14 : 24),
                    decoration: const BoxDecoration(
                      color: LutangaiColors.bg2,
                      border: Border(
                        left: BorderSide(color: LutangaiColors.surface),
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const Text(
                            'RECORDS',
                            style: TextStyle(
                              fontFamily: LutangaiFonts.display,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              fontStyle: FontStyle.italic,
                              color: LutangaiColors.text,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _RecordRow(
                            label: 'Endless best',
                            value: stats.bestEndless > 0
                                ? '${stats.bestEndless} m'
                                : '—',
                          ),
                          _RecordRow(
                            label: 'Daily run today',
                            value: dailyBest != null
                                ? formatRaceTime(dailyBest)
                                : '—',
                          ),
                          _RecordRow(label: 'Wins', value: '${stats.wins}'),
                          _RecordRow(
                            label: 'Podiums',
                            value: '${stats.podiums}',
                          ),
                          _RecordRow(
                            label: 'Cups won',
                            value: '${stats.cupWins}',
                          ),
                          _RecordRow(
                            label: 'Perfect flips',
                            value: '${stats.perfects}',
                          ),
                          _RecordRow(
                            label: 'Races run',
                            value: '${stats.races}',
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Times are kept on this device. Each one is also your ghost: race it from the results screen.',
                            style: TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontSize: 12,
                              color: LutangaiColors.muted,
                            ),
                          ),
                          if (!_sampleMode) ...<Widget>[
                            const SizedBox(height: 18),
                            Text(
                              'ACHIEVEMENTS  ${profile.achievements.length}/${AchievementCatalog.all.length}',
                              key: const ValueKey<String>('achievements-title'),
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.display,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                fontStyle: FontStyle.italic,
                                color: LutangaiColors.text,
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (final a in AchievementCatalog.all)
                              _AchievementRow(def: a, profile: profile),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AchievementRow extends StatelessWidget {
  const _AchievementRow({required this.def, required this.profile});
  final AchievementDef def;
  final PlayerProfile profile;

  @override
  Widget build(BuildContext context) {
    final unlocked = profile.achievements.containsKey(def.id);
    final progress = def.progressFor(profile).clamp(0, def.target);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                unlocked ? Icons.emoji_events : Icons.lock_outline,
                size: 14,
                color: unlocked ? LutangaiColors.accent : LutangaiColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  def.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: unlocked
                        ? LutangaiColors.text
                        : LutangaiColors.muted,
                  ),
                ),
              ),
              Text(
                unlocked ? 'DONE' : '$progress/${def.target}',
                style: const TextStyle(
                  fontFamily: LutangaiFonts.mono,
                  fontSize: 11,
                  color: LutangaiColors.muted,
                ),
              ),
            ],
          ),
          Text(
            def.description,
            style: const TextStyle(
              fontFamily: LutangaiFonts.sans,
              fontSize: 11,
              color: LutangaiColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: LutangaiColors.surface)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 13,
                color: LutangaiColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(
              fontFamily: LutangaiFonts.mono,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: LutangaiColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
