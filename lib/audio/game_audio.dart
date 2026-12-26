import 'dart:math' as math;

import '../game/settings.dart';
import '../rules/sim.dart';
import 'audio_backend.dart';
import 'audio_logic.dart';
import 'backend_factory.dart';
import 'sound_bank.dart';
import 'test_mode.dart';

/// All sound and vibration. The game calls these at fixed points; nothing
/// here may ever throw or block, and the game must play the same with it
/// silent.
///
/// This class decides *what* should be heard (see `audio_logic.dart` for the
/// sums); an [AudioBackend] does the playing. Nothing is heard before
/// [unlock], everything stops while the game is hidden or paused, and the
/// three settings are obeyed at every moment.
class GameAudio {
  GameAudio(this.settings, {AudioBackend? backend, math.Random? random})
      : _backend = backend ?? createBackend(),
        _rng = random ?? math.Random();

  final Settings settings;
  final AudioBackend _backend;
  final math.Random _rng;

  final MusicDirector _director = MusicDirector();
  final Fader _fader = Fader();
  final Duck _duck = Duck();
  final RateLimiter _limiter = RateLimiter();
  final Ladder _pickups = Ladder(Sfx.pickup.files.length, 0.6);
  final Ladder _pops = Ladder(Sfx.kill.files.length, 0.45);
  late final Shuffle _bolts = Shuffle(Sfx.bolt.files.length, _rng);

  /// How loud each kind of loop is when it is fully up.
  static const double _musicGain = 0.8, _cricketGain = 0.9, _humGain = 0.85, _mosquitoGain = 0.8;

  /// Loops that start and stop as one.
  static const List<List<Loop>> _groups = [
    Loop.night,
    [Loop.bright],
    [Loop.crickets],
    [Loop.hum],
    [Loop.mosquito],
  ];

  bool _unlocked = false, _hidden = false, _paused = false, _dead = false;
  int _failures = 0;

  /// Seconds of real time, for spacing sounds out.
  double _clock = 0;

  Phase _phase = Phase.ready;

  /// True during the hush before UP NEPA!: nothing at all may sound.
  bool _hush = false;

  /// The boss fell just before the hush: its sound waits for the light.
  bool _bossFell = false;
  double _bossFellAt = double.negativeInfinity;
  double _nightStartedAt = double.negativeInfinity;

  /// When the game-over tune last began, and how long it can ring.
  double _tuneAt = double.negativeInfinity;
  static const double _tuneTime = 4;

  final List<bool> _running = List.filled(Loop.values.length, false);

  /// True when the loop should next start from its beginning.
  final List<bool> _fresh = List.filled(Loop.values.length, true);
  final List<double> _sent = List.filled(Loop.values.length, -1);
  final List<double> _sentAt = List.filled(Loop.values.length, double.negativeInfinity);

  /// Load sounds. Called once at start-up; must not make any noise.
  Future<void> load() async {
    try {
      await _backend.load();
    } catch (_) {
      _dead = true;
    }
  }

  /// Called on the first press of Play. Browsers only allow sound after a
  /// press, so this is where sound may begin.
  void unlock() {
    if (!_unlocked) {
      _unlocked = true;
      _guard(_backend.unlock);
    }
    // Start the loops inside the press itself: some browsers insist.
    _apply();
  }

  /// Called when a press ends. Some browsers (Safari on a phone) only let
  /// sound begin then, so if it was switched on as the press landed and did
  /// not take, it is asked for again. Does nothing before [unlock].
  void wake() {
    if (!_unlocked || _dead || _hidden) return;
    _guard(_backend.unlock);
    _apply();
  }

  /// A press on a button or a menu. (Not part of the rules, so the screen
  /// that has the button calls this.)
  void click() => _play(Sfx.click);

  /// Called for every thing that happens in the rules.
  void event(SimEvent e, GameSim sim) {
    if (!_unlocked || _dead) return;
    // The music comes back with the light, but under the shout from its very
    // first note.
    if (e == SimEvent.upNepa) _duck.push(0.45, 1.7, snap: true);
    _see(sim);
    switch (e) {
      case SimEvent.shoot:
        _play(Sfx.bolt, file: _bolts.next());
      case SimEvent.enemyHit:
        _play(Sfx.hit);
      case SimEvent.enemyKilled:
        // The wave of light pops everything at once: keep that from drowning
        // the shout.
        final wave = sim.phase == Phase.wave;
        if (_limiter.allow(Sfx.kill, _clock, stretch: wave ? 2 : 1)) {
          _play(Sfx.kill, file: _pops.next(_clock), volume: wave ? 0.5 : 1, limited: false);
        }
      case SimEvent.unitPickup:
        if (_limiter.allow(Sfx.pickup, _clock)) {
          _play(Sfx.pickup, file: _pickups.next(_clock), limited: false);
        }
      case SimEvent.playerHit:
        _play(Sfx.hurt);
        _buzz(Buzz.heavy);
      case SimEvent.hitBlocked:
        _play(Sfx.block);
      case SimEvent.heal:
        _play(Sfx.heal);
      case SimEvent.meterFull:
        // The hush. Every sound stops dead; only the meter's relay clicks.
        if (_bossFell && _clock - _bossFellAt > 1.5) _bossFell = false;
        _hush = true;
        _guard(_backend.stopShots);
        _fader.silence();
        _duck.clear();
        _apply();
        _play(Sfx.meterFull);
      case SimEvent.upNepa:
        _hush = false;
        _play(_bossFell ? Sfx.bossDead : Sfx.flicker);
        _bossFell = false;
        _play(Sfx.upNepa);
        _buzz(Buzz.long);
      case SimEvent.upgradePicked:
        _play(Sfx.upgrade);
      case SimEvent.nightStart:
        if (sim.night <= 1) _startRun();
      case SimEvent.gameOver:
        _tuneAt = _clock;
        _play(Sfx.gameOver);
        _buzz(Buzz.long);
      case SimEvent.batteryPickup:
        _play(Sfx.battery);
      case SimEvent.fuelPickup:
        _play(Sfx.fuel);
      case SimEvent.generatorOn:
        _play(Sfx.genStart);
      case SimEvent.generatorOff:
        // When UP NEPA! switches it off, the moment has its own sounds.
        if (sim.phase == Phase.dark) _play(Sfx.genStop);
      case SimEvent.warning:
        _play(Sfx.warn);
      case SimEvent.snakeDash:
        _play(Sfx.dash);
      case SimEvent.split:
        _play(Sfx.split);
      case SimEvent.bossArrives:
        _play(Sfx.bossArrive);
        _duck.push(0.5, 1.4);
        _buzz(Buzz.medium);
      case SimEvent.bossSlam:
        _play(Sfx.bossSlam);
        _buzz(Buzz.heavy);
      case SimEvent.bossSpark:
        _play(Sfx.bossSpark);
      case SimEvent.bossSummon:
        _play(Sfx.bossSummon);
      case SimEvent.bossDefeated:
        // If the hush follows at once it would cut this off, so it is played
        // again with the light (see meterFull and upNepa above).
        _bossFell = true;
        _bossFellAt = _clock;
        _play(Sfx.bossDead);
    }
  }

  /// Called every frame: music that grows, hum, crickets.
  void update(double dt, GameSim sim, {required bool paused}) {
    if (_dead) return;
    _clock += dt;
    if (audioTest) _selfTest();
    if (!_unlocked) return;
    if (paused != _paused) {
      _paused = paused;
      _apply();
    }
    if (paused || _hidden) return;
    _see(sim);
    var mosquitoes = 0;
    for (final e in sim.enemies) {
      if (e.active && e.kind == EnemyKind.mosquito) mosquitoes++;
    }
    _director.aim(
      phase: sim.phase,
      phaseTime: sim.phaseTime,
      night: sim.night,
      meter: sim.meterTarget > 0 ? sim.meter / sim.meterTarget : 0,
      boss: sim.bossRules.fightOn,
      generator: sim.itemRules.generatorOn,
      mosquitoes: mosquitoes,
    );
    _fader.step(dt, _director.target);
    _duck.step(dt);
    _apply();
  }

  /// Called when a setting changes, and when the app is hidden or shown.
  void refresh({bool hidden = false}) {
    if (_dead) return;
    if (hidden != _hidden) {
      _hidden = hidden;
      _guard(() => _backend.hidden(hidden));
    }
    if (hidden || !settings.sound) _guard(_backend.stopShots);
    _apply();
  }

  // ── Inside ────────────────────────────────────────────────────────────────

  double _probedAt = 0;

  /// Only in a build made for checking the sound by machine.
  void _selfTest() {
    if (!_unlocked && _clock > 0.5) unlock();
    if (_clock - _probedAt < (_phase == Phase.silence ? 0.2 : 1)) return;
    _probedAt = _clock;
    // ignore: avoid_print
    print('AUDIO ${_phase.name} ${_backend.probe()}');
  }

  /// Notice a change of phase the moment it happens.
  void _see(GameSim sim) {
    final phase = sim.phase;
    if (phase == _phase) return;
    _phase = phase;
    // The hush lasts exactly as long as the silent phase.
    if (phase != Phase.silence) _hush = false;
    switch (phase) {
      case Phase.wave:
        // The bright music lands at full strength with the light.
        _fader.silence();
        _fader.level[Loop.bright.index] = 1;
      case Phase.fading:
        _play(Sfx.lightsOut);
      default:
    }
    _apply();
  }

  /// A new run begins: forget streaks, and bring the music in on its first
  /// beat (unless it started a moment ago with the very first press).
  void _startRun() {
    _limiter.reset();
    _hush = false;
    _bossFell = false;
    _duck.clear();
    // A quick restart must not have the last run's game-over tune ringing
    // over it. (Later than that there is nothing left to cut, and the click
    // of the button that started this run is long over either way.)
    if (_clock - _tuneAt < _tuneTime) _guard(_backend.stopShots);
    _tuneAt = double.negativeInfinity;
    if (_running[Loop.bed.index] && _clock - _nightStartedAt > 1) {
      _nightStartedAt = _clock;
      _guard(() => _backend.run(Loop.night, on: true, restart: true));
    }
  }

  void _play(Sfx sound, {int file = 0, double volume = 1, bool limited = true}) {
    if (!_unlocked || _dead || _hidden || !settings.sound) return;
    if (_hush && sound != Sfx.meterFull) return;
    if (limited && !_limiter.allow(sound, _clock)) return;
    final rate = sound.pitch > 0 ? 1 + (_rng.nextDouble() * 2 - 1) * sound.pitch : 1.0;
    final level = volume * (1 - _rng.nextDouble() * sound.soften);
    _guard(() => _backend.play(sound, file, level, rate));
  }

  void _buzz(Buzz kind) {
    if (settings.vibration && !_hidden && !_dead) _guard(() => _backend.buzz(kind));
  }

  /// Does the phase of the game call for this loop at all?
  bool _wanted(Loop l) {
    if (_hush) return false;
    switch (l) {
      case Loop.bright:
        return _phase == Phase.wave ||
            _phase == Phase.bright ||
            (_phase == Phase.fading && _fader.level[l.index] > 0.01);
      case Loop.hum:
      case Loop.mosquito:
        return _phase == Phase.dark && (_director.target[l.index] > 0 || _fader.level[l.index] > 0.01);
      default:
        return _phase == Phase.ready ||
            _phase == Phase.dark ||
            _phase == Phase.fading ||
            _phase == Phase.gameOver;
    }
  }

  double _gain(Loop l) {
    final level = _fader.level[l.index];
    return switch (l) {
      Loop.crickets => level * _cricketGain,
      Loop.hum => level * _humGain,
      Loop.mosquito => level * _mosquitoGain,
      _ => level * _musicGain * _duck.amount,
    };
  }

  /// Bring what is playing into line with what should be: start and stop
  /// loops (a group at a time, so its members stay in step) and pass on
  /// changes of loudness.
  void _apply() {
    if (!_unlocked || _dead) return;
    final live = !_hidden && !_paused;
    for (final group in _groups) {
      final first = group.first;
      final wanted = _wanted(first);
      if (!wanted) _fresh[first.index] = true;
      final on = wanted && live && (first.music ? settings.music : settings.sound);
      if (on == _running[first.index]) continue;
      for (final l in group) {
        _running[l.index] = on;
        if (on) _send(l, force: true);
      }
      final restart = on && _fresh[first.index];
      if (on) {
        _fresh[first.index] = false;
        if (first == Loop.bed) _nightStartedAt = _clock;
      }
      _guard(() => _backend.run(group, on: on, restart: restart));
    }
    for (final l in Loop.values) {
      if (_running[l.index]) _send(l);
    }
  }

  /// Tell the player a loop's loudness, but not more often than is useful.
  void _send(Loop l, {bool force = false}) {
    final i = l.index;
    final v = _gain(l);
    if (!force) {
      if ((v - _sent[i]).abs() < 0.004) return;
      if (_clock - _sentAt[i] < 0.04 && v != 0) return;
    }
    _sent[i] = v;
    _sentAt[i] = _clock;
    _guard(() => _backend.volume(l, v));
  }

  /// No failure in the sound may ever reach the game. After a run of them,
  /// sound switches itself off for good.
  void _guard(void Function() call) {
    if (_dead) return;
    try {
      call();
    } catch (_) {
      if (++_failures >= 20) _dead = true;
    }
  }
}
