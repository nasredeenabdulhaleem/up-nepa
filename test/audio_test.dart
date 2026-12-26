import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/audio/audio_backend.dart';
import 'package:up_nepa/audio/audio_logic.dart';
import 'package:up_nepa/audio/game_audio.dart';
import 'package:up_nepa/audio/sound_bank.dart';
import 'package:up_nepa/game/settings.dart';
import 'package:up_nepa/rules/sim.dart';

/// Writes down everything it is asked to do.
class FakeBackend extends AudioBackend {
  final List<String> log = [];
  final Set<Loop> running = {};
  final Map<Loop, double> volumes = {};
  final List<Buzz> buzzes = [];
  bool unlocked = false;
  int unlocks = 0;

  List<String> shots([String? name]) =>
      [for (final l in log) if (l.startsWith('play ') && (name == null || l.startsWith('play $name'))) l];

  @override
  Future<void> load() async {}

  @override
  void unlock() {
    unlocked = true;
    unlocks++;
  }

  @override
  void play(Sfx sound, int file, double volume, double rate) {
    expect(file, inInclusiveRange(0, sound.files.length - 1));
    expect(volume, inInclusiveRange(0, 1));
    expect(rate, inInclusiveRange(0.9, 1.1));
    log.add('play ${sound.name} $file');
  }

  @override
  void stopShots() => log.add('stopShots');

  @override
  void run(List<Loop> loops, {required bool on, bool restart = false}) {
    log.add('run ${loops.map((l) => l.name).join('+')} ${on ? 'on' : 'off'}${restart ? ' restart' : ''}');
    on ? running.addAll(loops) : running.removeAll(loops);
  }

  @override
  void volume(Loop loop, double volume) {
    expect(volume, inInclusiveRange(0, 1));
    volumes[loop] = volume;
  }

  @override
  void hidden(bool hidden) => log.add('hidden $hidden');

  @override
  void buzz(Buzz kind) => buzzes.add(kind);
}

/// Fails at everything.
class BrokenBackend implements AudioBackend {
  @override
  Future<void> load() => throw StateError('no sound here');

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('no sound here');
}

void main() {
  group('rate limiter', () {
    test('a sound cannot repeat sooner than its gap', () {
      final limiter = RateLimiter();
      expect(limiter.allow(Sfx.bolt, 10), isTrue);
      expect(limiter.allow(Sfx.bolt, 10.05), isFalse);
      expect(limiter.allow(Sfx.hit, 10.05), isTrue, reason: 'each sound has its own gap');
      expect(limiter.allow(Sfx.bolt, 10.0 + Sfx.bolt.gap + 0.001), isTrue);
    });

    test('the torch is held to one sound per 90 ms', () {
      expect(Sfx.bolt.gap, closeTo(0.09, 1e-9));
      final limiter = RateLimiter();
      var played = 0;
      for (var t = 0.0; t < 1.0; t += 0.01) {
        if (limiter.allow(Sfx.bolt, t)) played++;
      }
      expect(played, lessThanOrEqualTo(12));
    });

    test('a stretched gap lets fewer through', () {
      final limiter = RateLimiter();
      expect(limiter.allow(Sfx.kill, 0), isTrue);
      expect(limiter.allow(Sfx.kill, Sfx.kill.gap * 1.5, stretch: 2), isFalse);
      expect(limiter.allow(Sfx.kill, Sfx.kill.gap * 2.1, stretch: 2), isTrue);
    });
  });

  group('pickup ladder', () {
    test('quick pickups climb, a pause starts again, the top holds', () {
      final ladder = Ladder(8, 0.6);
      expect([for (var i = 0; i < 4; i++) ladder.next(i * 0.2)], [0, 1, 2, 3]);
      expect(ladder.next(5), 0);
      expect([for (var i = 1; i < 12; i++) ladder.next(5 + i * 0.1)].last, 7);
    });
  });

  test('shuffle never picks the same twice running', () {
    final shuffle = Shuffle(3, math.Random(4));
    var last = -1;
    final seen = <int>{};
    for (var i = 0; i < 200; i++) {
      final pick = shuffle.next();
      expect(pick, isNot(last));
      expect(pick, inInclusiveRange(0, 2));
      seen.add(last = pick);
    }
    expect(seen, {0, 1, 2});
    expect(Shuffle(1, math.Random(1)).next(), 0);
  });

  group('music director', () {
    List<double> aim(Phase phase, {int night = 1, double meter = 0, bool boss = false, double time = 5}) {
      final d = MusicDirector()
        ..aim(
          phase: phase,
          phaseTime: time,
          night: night,
          meter: meter,
          boss: boss,
          generator: false,
          mosquitoes: 0,
        );
      return d.target;
    }

    test('the first night starts with only the bed', () {
      final t = aim(Phase.dark);
      expect(t[Loop.bed.index], greaterThan(0.5));
      for (final l in [Loop.perc, Loop.bass, Loop.guitar, Loop.boss, Loop.bright]) {
        expect(t[l.index], 0, reason: l.name);
      }
      expect(t[Loop.crickets.index], greaterThan(0));
    });

    test('layers come in as the meter fills, in order, and never drop out', () {
      var before = aim(Phase.dark, meter: 0).toList();
      for (var m = 0.05; m <= 1.0001; m += 0.05) {
        final now = aim(Phase.dark, meter: m).toList();
        for (final l in [Loop.perc, Loop.bass, Loop.guitar]) {
          expect(now[l.index], greaterThanOrEqualTo(before[l.index]));
        }
        expect(now[Loop.perc.index], greaterThanOrEqualTo(now[Loop.bass.index]));
        expect(now[Loop.bass.index], greaterThanOrEqualTo(now[Loop.guitar.index]));
        before = now;
      }
      expect(before[Loop.perc.index], 1);
      expect(before[Loop.bass.index], 1);
    });

    test('later nights start fuller, and every layer is in by a full meter on night 3', () {
      expect(MusicDirector.intensity(2, 0.3), greaterThan(MusicDirector.intensity(1, 0.3)));
      expect(aim(Phase.dark, night: 3)[Loop.perc.index], greaterThan(0.8));
      final full = aim(Phase.dark, night: 3, meter: 1);
      for (final l in [Loop.bed, Loop.perc, Loop.bass, Loop.guitar]) {
        expect(full[l.index], greaterThan(0.7), reason: l.name);
      }
      expect(MusicDirector.intensity(99, 5), 1);
    });

    /// How much music there is: every layer but the bed (which makes room).
    double fullness(List<double> t) =>
        t[Loop.perc.index] + t[Loop.bass.index] + t[Loop.guitar.index] + t[Loop.boss.index];

    test('the music keeps growing: every night to the boss, and on through overtime', () {
      for (final meter in [0.0, 0.5]) {
        var before = fullness(aim(Phase.dark, night: 1, meter: meter));
        for (var night = 2; night <= MusicDirector.hottestNight; night++) {
          final now = fullness(aim(Phase.dark, night: night, meter: meter));
          expect(now, greaterThan(before + 0.02), reason: 'night $night, meter $meter');
          before = now;
        }
      }
      // After that it holds; it never falls back.
      expect(
        fullness(aim(Phase.dark, night: 40, meter: 0.5)),
        closeTo(fullness(aim(Phase.dark, night: MusicDirector.hottestNight, meter: 0.5)), 1e-9),
      );
    });

    test('the tense layer stays out of the story nights and creeps into overtime', () {
      for (var night = 1; night <= MusicDirector.storyNights; night++) {
        expect(aim(Phase.dark, night: night, meter: 1)[Loop.boss.index], 0, reason: 'night $night');
      }
      final early = aim(Phase.dark, night: MusicDirector.storyNights + 1, meter: 1);
      final late = aim(Phase.dark, night: 30, meter: 1);
      expect(early[Loop.boss.index], inExclusiveRange(0, 0.2));
      expect(late[Loop.boss.index], inInclusiveRange(0.5, 0.7), reason: 'under the guitar, never over it');
      expect(late[Loop.guitar.index], 1);
      expect(late[Loop.crickets.index], lessThan(early[Loop.crickets.index]));
      expect(late[Loop.bed.index], greaterThan(0.4));
      // Within one overtime night the meter still swells it.
      expect(
        aim(Phase.dark, night: 9, meter: 1)[Loop.boss.index],
        greaterThan(aim(Phase.dark, night: 9)[Loop.boss.index]),
      );
    });

    test('the boss swaps the guitar for the tense layer', () {
      final t = aim(Phase.dark, night: 5, meter: 0.5, boss: true);
      expect(t[Loop.boss.index], 1);
      expect(t[Loop.guitar.index], 0);
      expect(t[Loop.perc.index], 1);
    });

    test('the hush is silent, the bright time has its own music', () {
      expect(aim(Phase.silence, night: 4, meter: 1).every((v) => v == 0), isTrue);
      for (final phase in [Phase.wave, Phase.bright]) {
        final t = aim(phase, night: 4, meter: 1);
        expect(t[Loop.bright.index], 1);
        expect([for (final l in Loop.night) t[l.index]].every((v) => v == 0), isTrue);
      }
      expect(aim(Phase.gameOver, time: 0.5).every((v) => v == 0), isTrue, reason: 'room for the tune');
      expect(aim(Phase.gameOver, time: 3)[Loop.bed.index], greaterThan(0));
    });

    test('generator and mosquitoes have their loops', () {
      final d = MusicDirector()
        ..aim(phase: Phase.dark, phaseTime: 1, night: 3, meter: 0, boss: false, generator: true, mosquitoes: 2);
      expect(d.target[Loop.hum.index], 1);
      expect(d.target[Loop.mosquito.index], closeTo(0.5, 1e-9));
    });
  });

  test('the fader glides and never overshoots; the bright music snaps in', () {
    final fader = Fader();
    final target = List<double>.filled(Loop.values.length, 0);
    target[Loop.bass.index] = 1;
    target[Loop.bright.index] = 1;
    fader.step(1 / 60, target);
    expect(fader.level[Loop.bass.index], inExclusiveRange(0, 0.1));
    expect(fader.level[Loop.bright.index], greaterThan(0.4));
    for (var i = 0; i < 600; i++) {
      fader.step(1 / 60, target);
      expect(fader.level[Loop.bass.index], lessThanOrEqualTo(1));
    }
    expect(fader.level[Loop.bass.index], 1);
    target[Loop.bass.index] = 0.5;
    fader.step(10, target);
    expect(fader.level[Loop.bass.index], 0.5);
  });

  test('ducking drops, holds, and comes back', () {
    final duck = Duck()..push(0.45, 1, snap: true);
    expect(duck.amount, 0.45);
    for (var i = 0; i < 60; i++) {
      duck.step(1 / 60);
    }
    expect(duck.amount, closeTo(0.45, 1e-9));
    for (var i = 0; i < 120; i++) {
      duck.step(1 / 60);
    }
    expect(duck.amount, 1);
    duck.push(0.5, 1);
    duck.step(1 / 60);
    expect(duck.amount, inExclusiveRange(0.5, 1));
  });

  group('game audio', () {
    late FakeBackend fake;
    late Settings settings;
    late GameAudio audio;
    late GameSim sim;

    setUp(() {
      fake = FakeBackend();
      settings = Settings();
      audio = GameAudio(settings, backend: fake, random: math.Random(7));
      sim = GameSim(seed: 3);
    });

    void frames(int n, {bool paused = false}) {
      for (var i = 0; i < n; i++) {
        audio.update(1 / 60, sim, paused: paused);
      }
    }

    void start() {
      audio.unlock();
      sim.startRun();
      audio.event(SimEvent.nightStart, sim);
      frames(30);
    }

    test('nothing at all before Play is pressed', () {
      sim.startRun();
      audio.event(SimEvent.shoot, sim);
      audio.event(SimEvent.playerHit, sim);
      frames(60);
      audio.refresh();
      expect(fake.log, isEmpty);
      expect(fake.buzzes, isEmpty);
      expect(fake.unlocked, isFalse);
    });

    test('Play starts the night layers together, once, and the crickets', () {
      start();
      expect(fake.unlocked, isTrue);
      expect(fake.log.where((l) => l.startsWith('run bed')), ['run bed+perc+bass+guitar+boss on restart']);
      expect(fake.running, containsAll([...Loop.night, Loop.crickets]));
      expect(fake.running, isNot(contains(Loop.bright)));
      frames(120);
      expect(fake.volumes[Loop.bed], greaterThan(0.5));
      expect(fake.volumes[Loop.guitar], 0);
    });

    test('a burst of the same event makes one sound', () {
      start();
      for (var i = 0; i < 20; i++) {
        audio.event(SimEvent.shoot, sim);
        audio.event(SimEvent.enemyHit, sim);
        audio.event(SimEvent.enemyKilled, sim);
      }
      expect(fake.shots('bolt'), hasLength(1));
      expect(fake.shots('hit'), hasLength(1));
      expect(fake.shots('kill'), hasLength(1));
      frames(12);
      audio.event(SimEvent.shoot, sim);
      expect(fake.shots('bolt'), hasLength(2));
    });

    test('pickups in a row climb in pitch', () {
      start();
      for (var i = 0; i < 5; i++) {
        audio.event(SimEvent.unitPickup, sim);
        frames(6);
      }
      expect(fake.shots('pickup'), ['play pickup 0', 'play pickup 1', 'play pickup 2', 'play pickup 3', 'play pickup 4']);
      frames(90);
      audio.event(SimEvent.unitPickup, sim);
      expect(fake.shots('pickup').last, 'play pickup 0');
    });

    test('the hush is silent, then UP NEPA! brings the shout and the bright music', () {
      start();
      audio.event(SimEvent.heal, sim);
      fake.log.clear();
      sim.phase = Phase.silence;
      audio.event(SimEvent.meterFull, sim);
      expect(fake.log, contains('stopShots'));
      expect(fake.running, isEmpty, reason: 'every loop stops for the hush');
      expect(fake.shots(), ['play meterFull 0']);
      // Whatever else happens in the hush is not heard.
      audio.event(SimEvent.enemyKilled, sim);
      audio.event(SimEvent.generatorOff, sim);
      audio.event(SimEvent.bossDefeated, sim);
      frames(30);
      expect(fake.shots(), ['play meterFull 0']);
      expect(fake.running, isEmpty);

      sim.phase = Phase.wave;
      audio.event(SimEvent.upNepa, sim);
      expect(fake.shots('upNepa'), hasLength(1));
      expect(fake.shots('bossDead'), hasLength(1), reason: 'the boss fell in the hush: heard with the light');
      expect(fake.log, contains('run bright on restart'));
      expect(fake.running, {Loop.bright});
      expect(fake.volumes[Loop.bright], lessThan(0.5), reason: 'ducked under the shout');
      frames(300);
      expect(fake.volumes[Loop.bright], greaterThan(0.7), reason: 'and back up afterwards');

      // The light goes: the night music comes back from its first beat.
      fake.log.clear();
      sim.phase = Phase.fading;
      frames(1);
      expect(fake.log, contains('run bed+perc+bass+guitar+boss on restart'));
      expect(fake.shots('lightsOut'), hasLength(1));
      frames(200);
      expect(fake.running, isNot(contains(Loop.bright)));
    });

    test('settings are obeyed at once', () {
      start();
      settings.sound = false;
      audio.refresh();
      expect(fake.log.last, isNot(startsWith('play')));
      expect(fake.log, contains('stopShots'));
      expect(fake.running, isNot(contains(Loop.crickets)));
      expect(fake.running, contains(Loop.bed), reason: 'music is a separate setting');
      final before = fake.shots().length;
      audio.event(SimEvent.playerHit, sim);
      audio.event(SimEvent.bossSlam, sim);
      expect(fake.shots(), hasLength(before));
      expect(fake.buzzes, [Buzz.heavy, Buzz.heavy], reason: 'vibration is separate too');

      settings.vibration = false;
      audio.event(SimEvent.playerHit, sim);
      expect(fake.buzzes, hasLength(2));

      settings.music = false;
      audio.refresh();
      expect(fake.running, isEmpty);
      settings.music = true;
      settings.sound = true;
      audio.refresh();
      expect(fake.running, containsAll([...Loop.night, Loop.crickets]));
      expect(fake.log.last, isNot(contains('restart')), reason: 'switched back on, the music carries on');
    });

    test('everything stops while paused or hidden, and carries on after', () {
      start();
      frames(1, paused: true);
      expect(fake.running, isEmpty);
      frames(1);
      expect(fake.running, containsAll([...Loop.night, Loop.crickets]));
      expect(fake.log.last, isNot(contains('restart')));

      audio.refresh(hidden: true);
      expect(fake.running, isEmpty);
      expect(fake.log, containsAllInOrder(['hidden true', 'stopShots']));
      final before = fake.shots().length;
      audio.event(SimEvent.playerHit, sim);
      expect(fake.shots(), hasLength(before));
      audio.refresh();
      expect(fake.log, contains('hidden false'));
      expect(fake.running, containsAll([...Loop.night, Loop.crickets]));
    });

    test('the generator hums only while it runs', () {
      start();
      expect(fake.running, isNot(contains(Loop.hum)));
      sim.itemRules.generatorOn = true;
      audio.event(SimEvent.generatorOn, sim);
      frames(30);
      expect(fake.shots('genStart'), hasLength(1));
      expect(fake.running, contains(Loop.hum));
      expect(fake.volumes[Loop.hum], greaterThan(0.5));
      sim.itemRules.generatorOn = false;
      audio.event(SimEvent.generatorOff, sim);
      frames(60);
      expect(fake.shots('genStop'), hasLength(1));
      expect(fake.running, isNot(contains(Loop.hum)));
    });

    test('a new run after game over brings the music in from the top', () {
      start();
      frames(120);
      sim.phase = Phase.gameOver;
      audio.event(SimEvent.gameOver, sim);
      expect(fake.shots('gameOver'), hasLength(1));
      expect(fake.buzzes, [Buzz.long]);
      frames(200);
      fake.log.clear();
      sim.startRun();
      audio.event(SimEvent.nightStart, sim);
      expect(fake.log, contains('run bed+perc+bass+guitar+boss on restart'));
    });

    test('a quick restart cuts the game-over tune; a slow one has nothing to cut', () {
      start();
      frames(120);
      sim.phase = Phase.gameOver;
      audio.event(SimEvent.gameOver, sim);
      frames(60);
      fake.log.clear();
      sim.startRun();
      audio.event(SimEvent.nightStart, sim);
      expect(fake.log, contains('stopShots'));

      frames(120);
      sim.phase = Phase.gameOver;
      audio.event(SimEvent.gameOver, sim);
      frames(60 * 6);
      fake.log.clear();
      sim.startRun();
      audio.event(SimEvent.nightStart, sim);
      expect(fake.log, isNot(contains('stopShots')));
      // Nor does a later night of the same run cut anything.
      sim.night = 2;
      audio.event(SimEvent.nightStart, sim);
      expect(fake.log, isNot(contains('stopShots')));
    });

    test('the end of a press asks for sound again, but only once sound is allowed', () {
      audio.wake();
      expect(fake.unlocks, 0);
      expect(fake.log, isEmpty);
      audio.unlock();
      expect(fake.unlocks, 1);
      audio.wake();
      expect(fake.unlocks, 2);
      // Hidden, it stays asleep.
      audio.refresh(hidden: true);
      audio.wake();
      expect(fake.unlocks, 2);
    });

    test('a click is heard as soon as sound is allowed, not before', () {
      audio.click();
      expect(fake.shots('click'), isEmpty);
      audio.unlock();
      audio.click();
      expect(fake.shots('click'), hasLength(1));
    });

    test('every event can be played without trouble', () {
      start();
      for (final e in SimEvent.values) {
        frames(70);
        audio.event(e, sim);
      }
      audio.click();
    });

    test('a backend that fails at everything never reaches the game', () async {
      final broken = GameAudio(settings, backend: BrokenBackend());
      await broken.load();
      broken.unlock();
      sim.startRun();
      for (final e in SimEvent.values) {
        broken.event(e, sim);
        broken.update(1 / 60, sim, paused: false);
      }
      broken.refresh(hidden: true);
      broken.refresh();
      broken.click();
    });
  });

  test('the sound list has no duplicate or badly named files', () {
    final files = [for (final s in Sfx.values) ...s.files, for (final l in Loop.values) l.file];
    expect(files.toSet(), hasLength(files.length));
    for (final f in files) {
      expect(f, matches(RegExp(r'^[a-z0-9_]+\.(wav|mp3)$')));
    }
    expect(Sfx.upNepa.files, ['up_nepa.mp3']);
  });
}
