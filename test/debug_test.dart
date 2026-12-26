
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/game/layers/debug_layer.dart';
import 'package:up_nepa/game/layers/view_layer.dart';
import 'package:up_nepa/game/sim_view.dart';
import 'package:up_nepa/game/up_nepa_game.dart';
import 'package:up_nepa/main.dart';
import 'package:up_nepa/rules/sim.dart';

const dt = 1 / 60;

/// A layer that writes down every event it is told about.
class _Seen extends ViewLayer {
  final List<SimEvent> events = [];

  @override
  void event(SimEvent e, SimView v) => events.add(e);
}

void main() {
  group('tap counter', () {
    test('five quick taps fire, four do not', () {
      final c = TapCounter();
      for (var i = 0; i < 4; i++) {
        expect(c.tap(i * 0.3), isFalse);
      }
      expect(c.recent(1.0), 4);
      expect(c.tap(1.2), isTrue);
      // It starts again from nothing.
      expect(c.recent(1.2), 0);
      expect(c.tap(1.3), isFalse);
    });

    test('taps too far apart do not count', () {
      final c = TapCounter();
      for (var i = 0; i < 12; i++) {
        expect(c.tap(i * (b.debugTapWindow / 3)), isFalse);
      }
      // Old taps drop out, and a quick burst still works afterwards.
      var fired = false;
      for (var i = 0; i < 5; i++) {
        fired = c.tap(100 + i * 0.1);
      }
      expect(fired, isTrue);
    });
  });

  group('frame meter', () {
    test('a steady 60 frames a second reads as 60', () {
      final m = FrameMeter();
      for (var i = 0; i < 200; i++) {
        m.add(dt);
      }
      m.measure();
      expect(m.fps, closeTo(60, 0.5));
      expect(m.worstMs, closeTo(1000 / 60, 0.1));
    });

    test('the worst frame shows for a second, then drops out', () {
      final m = FrameMeter();
      for (var i = 0; i < 60; i++) {
        m.add(dt);
      }
      m.add(0.1);
      for (var i = 0; i < 40; i++) {
        m.add(dt);
      }
      m.measure();
      expect(m.worstMs, closeTo(100, 0.01));
      // The slow frame is older than the frame-rate window by now.
      expect(m.fps, closeTo(60, 0.5));
      for (var i = 0; i < 30; i++) {
        m.add(dt);
      }
      m.measure();
      expect(m.worstMs, closeTo(1000 / 60, 0.1));
    });

    test('an empty meter reads zero', () {
      final m = FrameMeter()..measure();
      expect(m.fps, 0);
      expect(m.worstMs, 0);
    });
  });

  group('debug layer', () {
    var pauses = 0;
    void pause() => pauses++;
    setUp(() => pauses = 0);

    /// Tap the middle of an area [times] times, a tenth of a second apart.
    bool tapArea(DebugLayer l, GameSim sim, Rect r, int times) {
      var swallowed = true;
      for (var i = 0; i < times; i++) {
        l.advance(0.1);
        swallowed = l.tapAt(sim, r.center.dx, r.center.dy, pause) && swallowed;
      }
      return swallowed;
    }

    test('the layout keeps the pause button clear of the secret area', () {
      expect(DebugLayer.layoutIsSound, isTrue);
      expect(DebugLayer.buttonHeight, greaterThanOrEqualTo(44));
    });

    test('five taps on the version number open it and do not start the game', () {
      final sim = GameSim(seed: 1);
      final l = DebugLayer();
      expect(tapArea(l, sim, DebugLayer.versionArea, 4), isTrue);
      expect(l.on, isFalse);
      expect(tapArea(l, sim, DebugLayer.versionArea, 1), isTrue);
      expect(l.on, isTrue);
      expect(sim.phase, Phase.ready);
    });

    test('slow taps do not open it', () {
      final sim = GameSim(seed: 1);
      final l = DebugLayer();
      for (var i = 0; i < 10; i++) {
        l.advance(b.debugTapWindow / 2);
        l.tapAt(sim, 270, 930, pause);
      }
      expect(l.on, isFalse);
    });

    test('the version area only works on the start screen; the HUD area always', () {
      final sim = GameSim(seed: 1)..startRun();
      final l = DebugLayer();
      expect(tapArea(l, sim, DebugLayer.versionArea, 5), isFalse);
      expect(l.on, isFalse);
      tapArea(l, sim, DebugLayer.hudArea, 5);
      expect(l.on, isTrue);
      tapArea(l, sim, DebugLayer.hudArea, 5);
      expect(l.on, isFalse);
    });

    test('during play, taps on the night number are counted but not swallowed', () {
      final sim = GameSim(seed: 1)..startRun();
      final l = DebugLayer();
      final c = DebugLayer.hudArea.center;
      for (var i = 0; i < b.debugTapCount; i++) {
        l.advance(0.1);
        expect(l.tapAt(sim, c.dx, c.dy, pause), isFalse, reason: 'the thumb can still start a drag here');
      }
      expect(l.on, isTrue, reason: 'the taps still counted');
    });

    test('outside play, taps on the night number are swallowed so they do not start a run', () {
      final sim = GameSim(seed: 1);
      final l = DebugLayer();
      final c = DebugLayer.hudArea.center;
      expect(l.tapAt(sim, c.dx, c.dy, pause), isTrue);
      sim.startRun();
      sim.hearts = 1;
      sim.spawnShade()!
        ..x = sim.px
        ..y = sim.py;
      sim.step(1 / 60, SimInput());
      expect(sim.phase, Phase.gameOver);
      expect(l.tapAt(sim, c.dx, c.dy, pause), isTrue);
    });

    test('the panel steps aside while the upgrade cards are up', () {
      final sim = GameSim(seed: 1)
        ..startRun()
        ..invincible = true;
      final l = DebugLayer()..toggle();
      // The third card lies under the panel.
      const x = 270.0, y = b.debugPanelTop + 40;
      expect(l.tapAt(sim, x, y, pause), isTrue);
      sim.fillMeter();
      final input = SimInput();
      while (!sim.choosing) {
        sim.step(1 / 60, input);
      }
      expect(l.panelShowing(sim), isFalse);
      expect(l.tapAt(sim, x, y, pause), isFalse, reason: 'the tap goes through to the card');
      sim.step(1 / 60, SimInput()..pick = 0);
      expect(l.panelShowing(sim), isTrue);
      expect(l.tapAt(sim, x, y, pause), isTrue);
    });

    test('taps elsewhere are left alone; the open panel swallows its own', () {
      final sim = GameSim(seed: 1)..startRun();
      final l = DebugLayer();
      expect(l.tapAt(sim, 270, 500, pause), isFalse);
      expect(l.tapAt(sim, 270, 805, pause), isFalse);
      l.toggle();
      expect(l.tapAt(sim, 270, 805, pause), isTrue);
      expect(l.tapAt(sim, 270, 500, pause), isFalse);
    });

    test('the pause button works only during play', () {
      final sim = GameSim(seed: 1);
      final l = DebugLayer();
      final c = DebugLayer.pauseArea.center;
      expect(l.tapAt(sim, c.dx, c.dy, pause), isFalse);
      expect(pauses, 0);
      sim.startRun();
      expect(l.tapAt(sim, c.dx, c.dy, pause), isTrue);
      expect(pauses, 1);
    });

    test('the pause button takes a press well outside its drawing', () {
      final sim = GameSim(seed: 1)..startRun();
      final l = DebugLayer();
      expect(DebugLayer.pauseHit, const Rect.fromLTRB(100, 0, 160, 56));
      for (final at in const [Offset(102, 2), Offset(158, 54), Offset(104, 50), Offset(130, 26)]) {
        expect(l.tapAt(sim, at.dx, at.dy, pause), isTrue, reason: '$at');
      }
      expect(pauses, 4);
      // Just outside it is not the button: the thumb may start a drag there.
      for (final at in const [Offset(98, 26), Offset(162, 26), Offset(130, 58)]) {
        expect(l.tapAt(sim, at.dx, at.dy, pause), isFalse, reason: '$at');
      }
      expect(pauses, 4);
    });

    test('buttons that change the rules go through the game; the others do not', () {
      final sim = GameSim(seed: 1)..startRun();
      final l = DebugLayer()..toggle();
      var acts = 0;
      void act(void Function() action) {
        acts++;
        action();
      }

      const top = b.debugPanelTop + 58 + 10, bottom = top + 50;
      l.tapAt(sim, 40, top, pause, act: act); // N-
      l.tapAt(sim, 160, top, pause, act: act); // N+
      expect(acts, 0);
      l.tapAt(sim, 232, top, pause, act: act); // GO
      expect(acts, 1);
      expect(sim.night, 2);
      l.tapAt(sim, 90, bottom, pause, act: act); // GOD
      expect(acts, 2);
      expect(sim.invincible, isTrue);
      l.tapAt(sim, 260, bottom, pause, act: act); // +HEART
      expect(acts, 3);
      l.tapAt(sim, 440, top, pause, act: act); // UP NEPA
      expect(acts, 4);
      l.tapAt(sim, 310, top, pause, act: act); // BOSS
      expect(acts, 5);
      expect(sim.night, b.debugBossNight);
      l.tapAt(sim, 440, bottom, pause, act: act); // HIDE
      expect(acts, 5);
    });

    test('the night chooser stays inside 1 to 30', () {
      final l = DebugLayer();
      l.changeNight(-1);
      expect(l.chosenNight, 1);
      for (var i = 0; i < 50; i++) {
        l.changeNight(1);
      }
      expect(l.chosenNight, 30);
      expect(b.debugMaxNight, 30);
    });

    test('the buttons do their jobs', () {
      final sim = GameSim(seed: 1);
      final l = DebugLayer()..toggle();
      final top = b.debugPanelTop + 58 + 10, bottom = top + 50;
      // N+ twice, then GO: night 3, straight from the start screen.
      l.tapAt(sim, 160, top, pause);
      l.tapAt(sim, 160, top, pause);
      expect(l.chosenNight, 3);
      l.tapAt(sim, 232, top, pause);
      expect(sim.night, 3);
      expect(sim.phase, Phase.dark);
      // N-.
      l.tapAt(sim, 40, top, pause);
      expect(l.chosenNight, 2);
      // GOD.
      l.tapAt(sim, 90, bottom, pause);
      expect(sim.invincible, isTrue);
      l.tapAt(sim, 90, bottom, pause);
      expect(sim.invincible, isFalse);
      // +HEART.
      sim.hearts = 1;
      l.tapAt(sim, 260, bottom, pause);
      expect(sim.hearts, 2);
      // UP NEPA.
      l.tapAt(sim, 440, top, pause);
      expect(sim.meter, sim.meterTarget);
      // BOSS: night 5 with a full meter.
      l.tapAt(sim, 310, top, pause);
      expect(sim.night, b.debugBossNight);
      expect(sim.meter, sim.meterTarget);
      // UP NEPA with the boss in the compound: it falls, and the huge one plays.
      sim.step(1 / 60, SimInput());
      expect(sim.bossRules.boss, isNotNull);
      l.tapAt(sim, 440, top, pause);
      expect(sim.bossRules.boss, isNull);
      expect(sim.hugeUpNepa, isTrue);
      expect(sim.phase, Phase.silence);
      sim.debugSkipToNight(1);
      // HIDE.
      expect(l.tapAt(sim, 440, bottom, pause), isTrue);
      expect(l.on, isFalse);
    });
  });

  group('what the buttons call', () {
    test('skipping to night 3 starts night 3 in the dark', () {
      final sim = GameSim(seed: 2)..debugSkipToNight(3);
      expect(sim.night, 3);
      expect(sim.phase, Phase.dark);
      expect(sim.activeEnemies, 0);
    });

    test('skipping forgets a carried fuel can and the units on the ground', () {
      final sim = GameSim(seed: 2)..debugSkipToNight(3);
      sim.itemRules.carryingFuel = true;
      sim.dropUnit(200, 300);
      sim.dropUnit(300, 400);
      sim.debugSkipToNight(4);
      expect(sim.itemRules.carryingFuel, isFalse);
      expect(sim.units.any((u) => u.active), isFalse);
      expect(sim.meter, 0);
    });

    test('a filled meter brings the hush on the next step', () {
      final sim = GameSim(seed: 2)
        ..startRun()
        ..fillMeter();
      sim.step(dt, SimInput());
      expect(sim.phase, Phase.silence);
    });

    test('invincible stops hits', () {
      final sim = GameSim(seed: 2)
        ..startRun()
        ..invincible = true;
      sim.spawnShade()!
        ..x = sim.px
        ..y = sim.py;
      for (var i = 0; i < 120; i++) {
        sim.step(dt, SimInput());
      }
      expect(sim.hurtPlayer(), isFalse);
      expect(sim.hearts, b.playerHearts);
    });
  });

  group('the game', () {
    test('togglePause only pauses a run that is on', () {
      final game = UpNepaGame();
      game.togglePause();
      expect(game.runPaused, isFalse);
      game.sim.startRun();
      game.togglePause();
      expect(game.runPaused, isTrue);
      game.togglePause();
      expect(game.runPaused, isFalse);
    });

    test('pausing or carrying on forgets a pending upgrade key', () {
      final game = UpNepaGame();
      game.sim.startRun();
      game.pendingPick = 1;
      game.togglePause();
      expect(game.pendingPick, isNull);
      game.pendingPick = 2;
      game.togglePause();
      expect(game.pendingPick, isNull);
    });

    test('keys the game does not use are left to the browser', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      final game = UpNepaGame();
      KeyEventResult press(LogicalKeyboardKey key, PhysicalKeyboardKey physical) => game.onKeyEvent(
            KeyDownEvent(logicalKey: key, physicalKey: physical, timeStamp: Duration.zero),
            {key},
          );
      expect(press(LogicalKeyboardKey.keyW, PhysicalKeyboardKey.keyW), KeyEventResult.handled);
      expect(press(LogicalKeyboardKey.keyR, PhysicalKeyboardKey.keyR), KeyEventResult.ignored);
      expect(press(LogicalKeyboardKey.f5, PhysicalKeyboardKey.f5), KeyEventResult.ignored);
      expect(press(LogicalKeyboardKey.tab, PhysicalKeyboardKey.tab), KeyEventResult.ignored);
      // A digit only picks while the cards are up.
      game.sim.startRun();
      expect(press(LogicalKeyboardKey.digit1, PhysicalKeyboardKey.digit1), KeyEventResult.handled);
      expect(game.pendingPick, isNull);
    });

    test('what a debug action sets off reaches the picture, though no step was taken', () {
      final game = UpNepaGame();
      game.view.game = game;
      final seen = _Seen();
      game.view.layers.add(seen);
      final sim = game.sim;
      game.debugAct(() => sim.debugSkipToNight(3));
      expect(seen.events.where((e) => e == SimEvent.nightStart), isNotEmpty, reason: 'the night banner');
      expect(game.debugTouched, isTrue);

      // Events of the last step are not told twice.
      sim.step(dt, SimInput());
      final old = sim.events.length;
      seen.events.clear();
      game.debugAct(() => sim.heal(1));
      expect(seen.events.length, sim.events.length - old);

      // The boss beaten by the display gets its ending.
      game.debugAct(() {
        sim.debugSkipToNight(b.debugBossNight);
        sim.fillMeter();
      });
      for (var i = 0; i < 60 * 30 && sim.bossRules.boss == null; i++) {
        game.update(dt);
      }
      expect(sim.bossRules.boss, isNotNull);
      for (var i = 0; i < 60 * 8 && sim.phase != Phase.dark; i++) {
        game.update(dt);
      }
      seen.events.clear();
      game.debugAct(sim.debugUpNepa);
      expect(seen.events, contains(SimEvent.bossDefeated));
    });

    test('a run the debug display touched is not kept as a best; the next honest one is', () {
      final game = UpNepaGame();
      game.view.game = game;
      final sim = game.sim;

      void playAndFall(int score) {
        game.requestStart();
        for (var i = 0; i < 60 * 2 && sim.phase != Phase.dark; i++) {
          sim.phaseTime += 1; // past the lock of the results screen
          game.update(dt);
        }
        expect(sim.phase, Phase.dark);
        if (score < 0) game.debugAct(() => sim.debugSkipToNight(9));
        sim
          ..score = score.abs()
          ..hearts = 1
          ..safety = 0;
        final shade = sim.spawnShade()!
          ..x = sim.px
          ..y = sim.py;
        for (var i = 0; i < 60 * 3 && sim.phase != Phase.gameOver; i++) {
          shade
            ..x = sim.px
            ..y = sim.py;
          game.update(dt);
        }
        expect(sim.phase, Phase.gameOver);
      }

      playAndFall(-900);
      expect(game.debugTouched, isTrue);
      expect(game.settings.best, 0);
      expect(game.settings.bestNights, 0, reason: 'the skipped nights were not survived');

      playAndFall(70);
      expect(game.debugTouched, isFalse);
      expect(game.settings.best, 70);
    });

    test('the debug layer is the last layer and can be reached', () {
      final game = UpNepaGame();
      expect(game.debugLayer, same(game.view.layers.last));
      game.view.game = game;
      // The layer's own tap goes through to the game's pause.
      game.sim.startRun();
      final c = DebugLayer.pauseArea.center;
      expect(game.debugLayer.tap(game.view, c.dx, c.dy), isTrue);
      expect(game.runPaused, isTrue);
    });
  });

  testWidgets('the display and the pause button draw without trouble', (tester) async {
    await tester.pumpWidget(const UpNepaApp());
    await tester.pump(const Duration(milliseconds: 100));
    final game = tester.widget<GameWidget<UpNepaGame>>(find.byType(GameWidget<UpNepaGame>)).game!;
    game.debugLayer.toggle();
    await tester.pump(const Duration(milliseconds: 300));
    game.sim.startRun();
    for (var i = 0; i < 5; i++) {
      game.debugLayer.tapAt(game.sim, 270, 26, game.togglePause);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.debugLayer.on, isFalse);
    game.debugLayer.toggle();
    game.togglePause();
    await tester.pump(const Duration(milliseconds: 300));
    expect(game.debugLayer.frames.fps, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}
