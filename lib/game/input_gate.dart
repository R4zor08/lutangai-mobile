import '../networking/protocol.dart';

/// Touch / keyboard / mouse input conditioning shared by every control surface.
///
/// All control surfaces (tap-anywhere, on-screen FLIP/SPRINT/SKILL buttons,
/// keyboard shortcuts, gamepad-like emulators) funnel into `RaceController`,
/// which asks this gate before acting. The gate provides two guarantees:
///
/// * **Duplicate-input prevention** - the same action repeated inside
///   [dedupeWindow] seconds is dropped. This swallows double delivery from
///   emulated mouse + touch events, a tap that lands on both a button and the
///   canvas, and keyboard auto-repeat leaking through. A human cannot tap
///   faster than ~20 times per second, so legitimate input is never lost.
/// * **Flip buffering** - a flip pressed a hair too early (airborne with the
///   air-switch already spent, or the same physics tick as the previous flip)
///   is remembered for [bufferWindow] seconds and replayed the moment the
///   runner is able to flip. This is the usual forgiveness window that makes
///   touch screens feel responsive.
///
/// The gate is deterministic: callers pass the clock value (`now`, in
/// seconds), so tests can drive it without wall-clock time.
class InputGate {
  InputGate({this.dedupeWindow = 0.05, this.bufferWindow = 0.11});

  /// Minimum spacing between two accepted presses of the same action.
  final double dedupeWindow;

  /// How long a rejected flip stays eligible to be replayed.
  final double bufferWindow;

  final Map<InputAction, double> _lastAccepted = <InputAction, double>{};
  double? _pendingFlipAt;

  int duplicatesDropped = 0;
  int flipsBuffered = 0;
  int bufferedFlipsReplayed = 0;
  int bufferedFlipsExpired = 0;

  bool get hasPendingFlip => _pendingFlipAt != null;

  /// Returns `true` when [action] pressed at [now] is a genuine new press.
  bool accept(InputAction action, double now) {
    final last = _lastAccepted[action];
    if (last != null && now >= last && now - last < dedupeWindow) {
      duplicatesDropped++;
      return false;
    }
    _lastAccepted[action] = now;
    return true;
  }

  /// Remember a flip that could not be applied right now.
  void bufferFlip(double now) {
    _pendingFlipAt = now;
    flipsBuffered++;
  }

  /// True when a buffered flip exists and is still within the window.
  bool pendingFlipFresh(double now) {
    final at = _pendingFlipAt;
    if (at == null) return false;
    return now - at <= bufferWindow;
  }

  /// Drop the buffered flip if its window elapsed. Returns true if dropped.
  bool expireStale(double now) {
    final at = _pendingFlipAt;
    if (at == null) return false;
    if (now - at > bufferWindow) {
      _pendingFlipAt = null;
      bufferedFlipsExpired++;
      return true;
    }
    return false;
  }

  /// Mark the buffered flip as consumed (applied).
  void consumeFlip() {
    if (_pendingFlipAt == null) return;
    _pendingFlipAt = null;
    bufferedFlipsReplayed++;
  }

  /// Forget everything (pause, restart, death, lifecycle interruption).
  void clear() {
    _pendingFlipAt = null;
    _lastAccepted.clear();
  }
}
