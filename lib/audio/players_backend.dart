import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'audio_backend.dart';
import 'sound_bank.dart';

/// Sound through `flame_audio` (the audioplayers plugin): Android and every
/// other place that is not a browser with Web Audio.
///
/// Every short sound has its own small ready-made player, so playing one is
/// only "stop, set volume, go". Loops have one player each. Every call into
/// the plugin is guarded; after a run of failures the whole thing switches
/// itself off quietly.
class PlayersBackend extends AudioBackend {
  final List<List<AudioPlayer?>> _shots = [for (final s in Sfx.values) List.filled(s.files.length, null)];
  final List<AudioPlayer?> _loops = List.filled(Loop.values.length, null);
  final List<bool> _on = List.filled(Loop.values.length, false);
  final List<double> _volume = List.filled(Loop.values.length, 0);

  bool _loopsReady = false;
  bool _dead = false;
  int _errors = 0;

  @override
  Future<void> load() async {
    try {
      AudioLogger.logLevel = AudioLogLevel.none;
      // Without this, on Android every sound effect would take the "audio
      // focus" and pause the music players of this very app.
      await AudioPlayer.global
          .setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    } catch (_) {
      // Not fatal: carry on with the defaults.
    }
    for (final l in Loop.values) {
      _loops[l.index] = await _make(l.file, loop: true);
    }
    _loopsReady = true;
    // Whatever was asked for while loading starts now, together.
    for (final l in Loop.values) {
      _setVolume(l);
    }
    _start([for (final l in Loop.values) if (_on[l.index]) l], restart: true);
    for (final s in Sfx.values) {
      for (var k = 0; k < s.files.length; k++) {
        _shots[s.index][k] = await _make(s.files[k], loop: false);
      }
    }
  }

  Future<AudioPlayer?> _make(String file, {required bool loop}) async {
    if (_dead) return null;
    try {
      final p = AudioPlayer();
      p.audioCache = FlameAudio.audioCache;
      await p.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.stop);
      // Short sounds use Android's low-delay sound pool.
      if (!loop) await p.setPlayerMode(PlayerMode.lowLatency);
      await p.setSource(AssetSource(file));
      return p;
    } catch (_) {
      _error();
      return null;
    }
  }

  /// Run plugin calls so that no failure, now or later, can escape.
  void _do(Future<void> Function() calls) {
    if (_dead) return;
    try {
      calls().catchError((Object _) => _error());
    } catch (_) {
      _error();
    }
  }

  void _error() {
    if (++_errors < 12 || _dead) return;
    // Something is badly wrong with sound on this device: give up quietly.
    _dead = true;
    for (final p in [..._loops, for (final list in _shots) ...list]) {
      try {
        p?.stop().catchError((Object _) {});
      } catch (_) {}
    }
  }

  @override
  void unlock() {}

  @override
  void play(Sfx sound, int file, double volume, double rate) {
    final p = _shots[sound.index][file];
    if (p == null) return;
    _do(() async {
      await p.stop();
      await p.setVolume(volume.clamp(0.0, 1.0));
      // In a browser's plain audio player a change of speed keeps the pitch,
      // so there it would do nothing useful.
      if (!kIsWeb && (rate - 1).abs() > 0.005) await p.setPlaybackRate(rate.clamp(0.5, 2.0));
      await p.resume();
    });
  }

  @override
  void stopShots() {
    for (final list in _shots) {
      for (final p in list) {
        if (p != null) _do(p.stop);
      }
    }
  }

  @override
  void run(List<Loop> loops, {required bool on, bool restart = false}) {
    for (final l in loops) {
      _on[l.index] = on;
    }
    if (!_loopsReady) return;
    if (on) {
      _start(loops, restart: restart);
    } else {
      for (final l in loops) {
        final p = _loops[l.index];
        if (p != null) _do(p.pause);
      }
    }
  }

  void _start(List<Loop> loops, {required bool restart}) {
    for (final l in loops) {
      final p = _loops[l.index];
      if (p == null) continue;
      _do(() async {
        if (restart) await p.seek(Duration.zero);
        await p.resume();
      });
    }
  }

  @override
  void volume(Loop loop, double volume) {
    _volume[loop.index] = volume.clamp(0.0, 1.0);
    if (_loopsReady) _setVolume(loop);
  }

  void _setVolume(Loop loop) {
    final p = _loops[loop.index];
    if (p != null) _do(() => p.setVolume(_volume[loop.index]));
  }

  @override
  void hidden(bool hidden) {}

  @override
  void buzz(Buzz kind) => buzzPhone(kind);
}

/// A short buzz, where the device can. Never throws.
void buzzPhone(Buzz kind) {
  try {
    final call = switch (kind) {
      Buzz.light => HapticFeedback.lightImpact(),
      Buzz.medium => HapticFeedback.mediumImpact(),
      Buzz.heavy => HapticFeedback.heavyImpact(),
      Buzz.long => HapticFeedback.vibrate(),
    };
    call.catchError((Object _) {});
  } catch (_) {}
}
