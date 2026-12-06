/// Display formatting helpers ported from `src/shared/ui/format.ts`.
String formatRaceTime(double t) {
  final m = (t / 60).floor();
  final s = (t % 60).floor();
  final cs = ((t * 100) % 100).floor();
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
}

String formatBestTime(double t) {
  final m = (t / 60).floor();
  final s = (t % 60).toStringAsFixed(1).padLeft(4, '0');
  return '$m:$s';
}

String ordinal(int n) {
  const s = <String>['th', 'st', 'nd', 'rd'];
  final v = n % 100;
  if (v >= 11 && v <= 13) return 'th';
  final d = n % 10;
  return d < s.length ? s[d] : 'th';
}
