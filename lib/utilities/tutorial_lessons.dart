import '../models/enums.dart';

/// Interactive tutorial objectives checked off live as the player executes them.
enum LessonGoal {
  flip,
  ceiling,
  airflip,
  perfect,
  pad,
  slip,
  sprint,
  hit,
  checkpoint,
}

class TutorialLessonDef {
  const TutorialLessonDef({
    required this.title,
    required this.text,
    this.goal,
    this.goalText,
    this.sections = const <List<FeatureKind>>[],
    this.pad = false,
    this.orb = false,
    this.meter,
    this.unlockSprint = false,
    this.unlockSkill = false,
  });

  final String title;
  final String text;
  final LessonGoal? goal;
  final String? goalText;
  final List<List<FeatureKind>> sections;
  final bool pad;
  final bool orb;
  final double? meter;
  final bool unlockSprint;
  final bool unlockSkill;
}

/// Official 12-lesson tutorial sequence ported 1:1 from `LESSONS` in `src/shared/game/level.ts`.
abstract final class TutorialLessons {
  static const List<TutorialLessonDef> all = <TutorialLessonDef>[
    TutorialLessonDef(
      title: 'Automatic running',
      text: 'Your runner moves on its own. You only control gravity.',
      sections: <List<FeatureKind>>[<FeatureKind>[]],
    ),
    TutorialLessonDef(
      title: 'Flip gravity',
      text: 'Tap Flip (or the screen) to flip gravity. Cross the gap on the ceiling.',
      goal: LessonGoal.flip,
      goalText: 'Flip gravity',
      sections: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorGap],
        <FeatureKind>[FeatureKind.floorGap],
      ],
    ),
    TutorialLessonDef(
      title: 'Ceiling running',
      text: 'Upside down is just another floor. Flip back before the ceiling ends.',
      goal: LessonGoal.ceiling,
      goalText: 'Run along the ceiling',
      sections: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.ceilGap, FeatureKind.floorGap],
        <FeatureKind>[FeatureKind.floorGap, FeatureKind.ceilGap],
      ],
    ),
    TutorialLessonDef(
      title: 'Read the obstacles',
      text: 'Spikes, gaps and blocks close off one side. Pick the side that is clear.',
      sections: <List<FeatureKind>>[
        <FeatureKind>[
          FeatureKind.floorSpikes,
          FeatureKind.hang,
          FeatureKind.ceilSpikes,
        ],
        <FeatureKind>[
          FeatureKind.pillar,
          FeatureKind.floorGap,
          FeatureKind.ceilSpikes,
        ],
      ],
    ),
    TutorialLessonDef(
      title: 'Mid-air rescue',
      text: 'You get one flip in the air. Use it to change your mind before you land.',
      goal: LessonGoal.airflip,
      goalText: 'Flip while airborne',
      sections: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorGap, FeatureKind.ceilGap],
        <FeatureKind>[FeatureKind.ceilGap, FeatureKind.floorGap],
      ],
    ),
    TutorialLessonDef(
      title: 'Perfect flips',
      text: 'Flip right at the edge of a hazard for a burst of speed and sprint charge.',
      goal: LessonGoal.perfect,
      goalText: 'Land a perfect flip',
      sections: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorSpikes, FeatureKind.ceilSpikes],
        <FeatureKind>[
          FeatureKind.floorGap,
          FeatureKind.ceilSpikes,
          FeatureKind.floorSpikes,
        ],
      ],
    ),
    TutorialLessonDef(
      title: 'Boost pads',
      text: 'Yellow strips on the track give a burst of speed. Stay on their side.',
      goal: LessonGoal.pad,
      goalText: 'Hit a boost pad',
      pad: true,
      sections: <List<FeatureKind>>[
        <FeatureKind>[],
        <FeatureKind>[FeatureKind.pillar],
      ],
    ),
    TutorialLessonDef(
      title: 'Slipstream',
      text: 'Tuck in right behind Bolt on the same side. The draft charges your sprint.',
      goal: LessonGoal.slip,
      goalText: 'Ride the slipstream',
      sections: <List<FeatureKind>>[<FeatureKind>[], <FeatureKind>[]],
    ),
    TutorialLessonDef(
      title: 'Sprint',
      text: 'Half a meter buys a sprint. Tap Sprint to fire it. A full meter fires an Overdrive.',
      goal: LessonGoal.sprint,
      goalText: 'Sprint once',
      meter: 0.6,
      unlockSprint: true,
      sections: <List<FeatureKind>>[
        <FeatureKind>[],
        <FeatureKind>[FeatureKind.floorGap],
      ],
    ),
    TutorialLessonDef(
      title: 'Knock-ups',
      text: 'Run through the blue orb, then press E or tap Skill to launch Bolt off the track.',
      goal: LessonGoal.hit,
      goalText: 'Launch Bolt',
      orb: true,
      unlockSprint: true,
      unlockSkill: true,
      sections: <List<FeatureKind>>[<FeatureKind>[], <FeatureKind>[]],
    ),
    TutorialLessonDef(
      title: 'Checkpoints',
      text: 'Wipe out and you restart at the last flag, so a slip costs time, not the race.',
      goal: LessonGoal.checkpoint,
      goalText: 'Pass a checkpoint',
      unlockSprint: true,
      unlockSkill: true,
      sections: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorGap],
        <FeatureKind>[FeatureKind.ceilSpikes, FeatureKind.floorGap],
      ],
    ),
    TutorialLessonDef(
      title: 'Race to the flag',
      text: 'That is everything. Beat Bolt to the checkered gate.',
      unlockSprint: true,
      unlockSkill: true,
      sections: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorGap, FeatureKind.ceilGap],
        <FeatureKind>[FeatureKind.floorSpikes, FeatureKind.hang],
      ],
    ),
  ];
}
