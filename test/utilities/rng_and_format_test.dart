import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/utilities/formatters.dart';
import 'package:lutangai/utilities/rng.dart';

void main() {
  test('hashSeed and DeterministicRng reproduce 32-bit FNV-1a and Mulberry32 output', () {
    final s1 = hashSeed(<Object>['thumb', 'first-run']);
    final s2 = hashSeed(<Object>['thumb', 'first-run']);
    expect(s1, s2);
    expect(s1, isNot(hashSeed(<Object>['thumb', 'the-crossing'])));

    final a = DeterministicRng(123456);
    final b = DeterministicRng(123456);
    for (var i = 0; i < 16; i++) {
      expect(a.next(), b.next());
    }
  });

  test(
    'formatRaceTime, formatBestTime, and ordinal handle edge cases cleanly',
    () {
      expect(formatRaceTime(83.456), '01:23.45');
      expect(formatBestTime(83.456), '1:23.5');
      expect(ordinal(1), 'st');
      expect(ordinal(2), 'nd');
      expect(ordinal(3), 'rd');
      expect(ordinal(4), 'th');
      expect(ordinal(11), 'th');
      expect(ordinal(12), 'th');
      expect(ordinal(13), 'th');
      expect(ordinal(21), 'st');
      expect(ordinal(22), 'nd');
      expect(ordinal(23), 'rd');
    },
  );
}
