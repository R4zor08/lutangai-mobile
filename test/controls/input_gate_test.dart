import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/game/input_gate.dart';
import 'package:lutangai/networking/protocol.dart';

void main() {
  group('InputGate duplicate-input prevention', () {
    test('drops the same action repeated inside the dedupe window', () {
      final g = InputGate();
      expect(g.accept(InputAction.switchGravity, 1.000), isTrue);
      // Emulated mouse+touch double delivery, same frame / 20 ms later.
      expect(g.accept(InputAction.switchGravity, 1.000), isFalse);
      expect(g.accept(InputAction.switchGravity, 1.020), isFalse);
      expect(g.duplicatesDropped, 2);
      // A genuinely new press well after the window is accepted.
      expect(g.accept(InputAction.switchGravity, 1.080), isTrue);
    });

    test('different actions never dedupe each other', () {
      final g = InputGate();
      expect(g.accept(InputAction.switchGravity, 2.0), isTrue);
      expect(g.accept(InputAction.sprint, 2.0), isTrue);
      expect(g.accept(InputAction.skill, 2.0), isTrue);
    });

    test('a human tapping at 10 Hz is never throttled', () {
      final g = InputGate();
      for (var i = 0; i < 50; i++) {
        expect(g.accept(InputAction.switchGravity, i * 0.1), isTrue);
      }
      expect(g.duplicatesDropped, 0);
    });
  });

  group('InputGate flip buffering', () {
    test('a buffered flip stays fresh only for the buffer window', () {
      final g = InputGate();
      g.bufferFlip(5.0);
      expect(g.hasPendingFlip, isTrue);
      expect(g.pendingFlipFresh(5.05), isTrue);
      expect(g.pendingFlipFresh(5.20), isFalse);
      expect(g.expireStale(5.05), isFalse);
      expect(g.hasPendingFlip, isTrue);
      expect(g.expireStale(5.20), isTrue);
      expect(g.hasPendingFlip, isFalse);
      expect(g.bufferedFlipsExpired, 1);
    });

    test('consumeFlip clears the buffer and counts the replay', () {
      final g = InputGate();
      g.bufferFlip(1.0);
      g.consumeFlip();
      expect(g.hasPendingFlip, isFalse);
      expect(g.bufferedFlipsReplayed, 1);
      g.consumeFlip(); // idempotent
      expect(g.bufferedFlipsReplayed, 1);
    });

    test('clear() forgets pending flips and dedupe history', () {
      final g = InputGate();
      g.accept(InputAction.switchGravity, 1.0);
      g.bufferFlip(1.0);
      g.clear();
      expect(g.hasPendingFlip, isFalse);
      expect(g.accept(InputAction.switchGravity, 1.001), isTrue);
    });
  });
}
