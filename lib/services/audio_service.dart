import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/asset_manifest.dart';
import '../models/settings_model.dart';

/// Audio & haptics gateway backed by `flame_audio` using the 24 SFX + 3 BPM WAVs.
class AudioService {
  /// Hard cap on concurrent one-shots. Creating/disposing players is expensive;
  /// when saturated we drop new SFX instead of hitching the frame with stop/dispose.
  static const int _maxLiveSfxPlayers = 8;

  /// Minimum gap between identical gameplay SFX so rapid flip/sprint/skill taps
  /// cannot flood the audio backend (main cause of input-triggered lag).
  static const double _spamSfxGap = 0.045;
  static const Set<String> _spamSfxIds = <String>{
    'switch',
    'land',
    'sprint',
    'overdrive',
    'sling',
    'chain',
    'bump',
    'perfect',
    'orb',
    'pad',
    'click',
  };

  bool _preloaded = false;
  bool enabled = true;
  bool hapticsEnabled = true;
  double sfxVolume = 1.0;
  double musicVolume = 0.8;
  int _activeIntensity = -1;
  bool _musicPaused = false;
  bool _backgrounded = false;
  bool _bgmTouched = false;
  bool? _musicSlow;
  int _bgmEpoch = 0;
  Future<void> _bgmQueue = Future<void>.value();
  final Set<AudioPlayer> _liveSfx = <AudioPlayer>{};
  final Set<Future<void>> _pendingSfx = <Future<void>>{};
  final Map<String, int> _lastSfxMs = <String, int>{};
  int get debugActiveSfxPlayers => _liveSfx.length;
  int get debugPendingSfxOps => _pendingSfx.length;

  void _ignoreAsync(Future<void> future) {
    unawaited(future.catchError((Object _) {}));
  }

  Future<void> _enqueueBgm(Future<void> Function() action) {
    final next = _bgmQueue.then((_) => action(), onError: (Object _) => action());
    _bgmQueue = next.catchError((Object _) {});
    return next;
  }

  void applySettings(GameSettings settings) {
    enabled = settings.soundEnabled;
    hapticsEnabled = settings.haptics;
    sfxVolume = settings.sfx.clamp(0.0, 1.0);
    musicVolume = settings.music.clamp(0.0, 1.0);
    if (!enabled || musicVolume <= 0) {
      stopMusic();
    } else if (_activeIntensity >= 0 && _bgmTouched) {
      _ignoreAsync(
        _enqueueBgm(() async {
          if (_activeIntensity >= 0 && _bgmTouched && enabled && musicVolume > 0) {
            await FlameAudio.bgm.audioPlayer.setVolume(musicVolume);
          }
        }),
      );
    }
  }

  Future<void> preloadAll() async {
    if (_preloaded) return;
    try {
      await FlameAudio.audioCache.loadAll(<String>[
        for (final id in LutangaiAssets.sfxIds) LutangaiAssets.sfxFlame(id),
        for (final track in LutangaiAssets.musicTracks)
          LutangaiAssets.musicFlame(track),
      ]);
      _preloaded = true;
    } catch (err) {
      debugPrint('AudioService preload skipped: $err');
    }
  }

  Future<void> playSfx(String id) async {
    if (!enabled || sfxVolume <= 0) return;

    // Drop spammy gameplay SFX that arrive faster than humans can usefully hear.
    if (_spamSfxIds.contains(id)) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final last = _lastSfxMs[id];
      if (last != null && nowMs - last < (_spamSfxGap * 1000).round()) {
        return;
      }
      _lastSfxMs[id] = nowMs;
    }

    // Saturated: skip rather than stop/dispose mid-frame (that path lagged
    // hard when FLIP was mashed).
    if (_liveSfx.length >= _maxLiveSfxPlayers) return;

    late final Future<void> op;
    op = () async {
      try {
        if (_liveSfx.length >= _maxLiveSfxPlayers) return;
        final player = await FlameAudio.play(
          LutangaiAssets.sfxFlame(id),
          volume: sfxVolume.clamp(0.0, 1.0),
        );
        if (_liveSfx.length >= _maxLiveSfxPlayers) {
          // Race: another SFX landed while we awaited create — drop this one.
          try {
            await player.stop();
            await player.dispose();
          } catch (_) {}
          return;
        }
        _liveSfx.add(player);
        unawaited(
          player.onPlayerComplete.first.then((_) {
            _liveSfx.remove(player);
            _ignoreAsync(() async {
              try {
                await player.dispose();
              } catch (_) {}
            }());
          }).catchError((Object _) {
            _liveSfx.remove(player);
          }),
        );
      } catch (err) {
        debugPrint('AudioService.playSfx($id) ignored: $err');
      }
    }();
    _pendingSfx.add(op);
    // Never block the caller / game loop on SFX completion.
    unawaited(
      op.whenComplete(() {
        _pendingSfx.remove(op);
      }),
    );
  }

  /// Whether the app is currently backgrounded (music silenced).
  bool get backgrounded => _backgrounded;

  /// App left the foreground: silence background music (all game modes).
  void onAppBackgrounded() {
    if (_backgrounded) return;
    _backgrounded = true;
    if (_activeIntensity < 0 || _musicPaused || !_bgmTouched) return;
    final epoch = ++_bgmEpoch;
    _ignoreAsync(
      _enqueueBgm(() async {
        if (epoch != _bgmEpoch) return;
        await FlameAudio.bgm.pause();
      }),
    );
  }

  /// App returned to the foreground: resume music unless a race pause still
  /// owns it (a paused single-player race keeps the music paused).
  void onAppResumed() {
    if (!_backgrounded) return;
    _backgrounded = false;
    if (_activeIntensity < 0 ||
        _musicPaused ||
        !_bgmTouched ||
        !enabled ||
        musicVolume <= 0) {
      return;
    }
    final epoch = ++_bgmEpoch;
    _ignoreAsync(
      _enqueueBgm(() async {
        if (epoch != _bgmEpoch ||
            _backgrounded ||
            _musicPaused ||
            _activeIntensity < 0 ||
            !enabled ||
            musicVolume <= 0) {
          return;
        }
        await FlameAudio.bgm.resume();
      }),
    );
  }

  void tickMusic(int intensity, {bool slow = false}) {
    if (!enabled || musicVolume <= 0) {
      stopMusic();
      return;
    }
    if (_backgrounded) return;
    final clamped = intensity.clamp(0, 2);
    if (_activeIntensity == clamped && !_musicPaused) {
      // Only touch playback rate when the slow-mo flag actually changes —
      // enqueuing setPlaybackRate every frame flooded the BGM queue and
      // stalled the race near the finish line.
      if (_bgmTouched && _musicSlow != slow) {
        _musicSlow = slow;
        final epoch = _bgmEpoch;
        _ignoreAsync(
          _enqueueBgm(() async {
            if (epoch != _bgmEpoch ||
                _activeIntensity != clamped ||
                _musicPaused) {
              return;
            }
            await FlameAudio.bgm.audioPlayer.setPlaybackRate(slow ? 0.5 : 1.0);
          }),
        );
      }
      return;
    }
    _musicSlow = slow;
    _activeIntensity = clamped;
    _musicPaused = false;
    _bgmTouched = true;
    final epoch = ++_bgmEpoch;
    final track = LutangaiAssets.musicTracks[clamped];
    _ignoreAsync(
      _enqueueBgm(() async {
        if (epoch != _bgmEpoch ||
            _activeIntensity < 0 ||
            _musicPaused ||
            _backgrounded ||
            !enabled ||
            musicVolume <= 0) {
          return;
        }
        await FlameAudio.bgm.play(
          LutangaiAssets.musicFlame(track),
          volume: musicVolume.clamp(0.0, 1.0),
        );
        if (epoch != _bgmEpoch || _activeIntensity < 0 || !enabled || musicVolume <= 0) {
          await FlameAudio.bgm.stop();
        } else if (_musicPaused || _backgrounded) {
          await FlameAudio.bgm.pause();
        }
      }),
    );
  }

  void pauseMusic() {
    if (_activeIntensity < 0 || _musicPaused || !_bgmTouched) return;
    _musicPaused = true;
    final epoch = ++_bgmEpoch;
    _ignoreAsync(
      _enqueueBgm(() async {
        if (epoch != _bgmEpoch || !_musicPaused) return;
        await FlameAudio.bgm.pause();
      }),
    );
  }

  void resumeMusic() {
    if (!_musicPaused || !_bgmTouched || !enabled || musicVolume <= 0) return;
    _musicPaused = false;
    if (_backgrounded) return;
    final epoch = ++_bgmEpoch;
    _ignoreAsync(
      _enqueueBgm(() async {
        if (epoch != _bgmEpoch || _musicPaused || _backgrounded || _activeIntensity < 0) {
          return;
        }
        await FlameAudio.bgm.resume();
      }),
    );
  }

  void stopMusic() {
    final wasActive = _activeIntensity >= 0 || _bgmTouched;
    _activeIntensity = -1;
    _musicPaused = false;
    if (!wasActive) return;
    _bgmTouched = false;
    final epoch = ++_bgmEpoch;
    _ignoreAsync(
      _enqueueBgm(() async {
        if (epoch != _bgmEpoch) return;
        await FlameAudio.bgm.stop();
      }),
    );
  }

  /// Stops BGM and any live one-shot SFX players and waits for frame callbacks
  /// (`FramePositionUpdater`) to cancel cleanly (used by integration tests).
  Future<void> stopAllAsync() async {
    _activeIntensity = -1;
    _musicPaused = false;
    final hadBgm = _bgmTouched;
    _bgmTouched = false;
    ++_bgmEpoch;
    try {
      await _bgmQueue;
    } catch (_) {}
    if (hadBgm) {
      try {
        await FlameAudio.bgm.stop();
      } catch (_) {}
    }
    if (_pendingSfx.isNotEmpty) {
      await Future.wait(_pendingSfx.toList(growable: false))
          .catchError((Object _) => <void>[]);
    }
    final sfxCopy = _liveSfx.toList(growable: false);
    _liveSfx.clear();
    for (final p in sfxCopy) {
      try {
        await p.stop();
        await p.dispose();
      } catch (_) {}
    }
  }

  void dispose() {
    _ignoreAsync(stopAllAsync());
    stopMusic();
  }

  void buzz([bool heavy = false]) {
    if (!hapticsEnabled) return;
    try {
      if (heavy) {
        _ignoreAsync(HapticFeedback.heavyImpact());
      } else {
        _ignoreAsync(HapticFeedback.mediumImpact());
      }
    } catch (_) {}
  }
}
