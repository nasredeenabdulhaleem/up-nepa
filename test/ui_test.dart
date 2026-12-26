import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/game/layers/debug_layer.dart';
import 'package:up_nepa/game/layers/ui_layer.dart';
import 'package:up_nepa/game/sim_view.dart';
import 'package:up_nepa/game/ui/kit.dart';
import 'package:up_nepa/game/ui/layout.dart';
import 'package:up_nepa/game/ui/share.dart';
import 'package:up_nepa/game/ui/teaching.dart';
import 'package:up_nepa/game/ui/title.dart';
import 'package:up_nepa/game/up_nepa_game.dart';
import 'package:up_nepa/rules/sim.dart';

const dt = 1 / 60;

/// A game whose view can be used without a screen.
UpNepaGame makeGame() {
  final game = UpNepaGame();
  game.view.game = game;
  return game;
}

UiLayer uiOf(UpNepaGame game) => game.view.layers.whereType<UiLayer>().first;

/// Offer a tap to the layers the way the game does; true if one took it.
bool tapLayers(UpNepaGame game, Offset at) {
  for (final l in game.view.layers.reversed) {
    if (l.tap(game.view, at.dx, at.dy)) return true;
  }
  return false;
}

/// What the device reports when a press ends. Without a pointer service (a
/// plain test) the share button acts at once, and there is nothing to lift.
void liftFinger() {
  try {
    GestureBinding.instance.pointerRouter.route(const PointerUpEvent());
  } catch (_) {}
}

void endRun(GameSim sim, SimView view) {
  sim.hearts = 1;
  sim.spawnShade()!
    ..x = sim.px
    ..y = sim.py;
  sim.step(dt, SimInput());
  expect(sim.phase, Phase.gameOver);
  for (final e in sim.events) {
    view.event(e);
  }
}

void main() {
  group('share text', () {
    test('counts nights in good English', () {
      expect(shareText(6), 'I survived 6 nights without light. Beat me: $shareLink');
      expect(shareText(1), 'I survived 1 night without light. Beat me: $shareLink');
      expect(shareText(0), 'The dark got me on night 1. Beat me: $shareLink');
      expect(shareLink, 'https://nasredeenabdulhaleem.github.io/up-nepa/');
    });

    test('the results line reads sensibly for any run', () {
      expect(survivedLine(0), 'Lost on the first night');
      expect(survivedLine(1), 'Survived 1 night');
      expect(survivedLine(12), 'Survived 12 nights');
    });

    test('sharing falls back to copying, and never throws', () async {
      final copied = <String>[];
      Future<void> works(String t) async {}
      Future<void> fails(String t) async => throw StateError('no share sheet');
      Future<void> copy(String t) async => copied.add(t);

      expect(await shareOrCopy('a', share: works, copy: copy), ShareOutcome.shared);
      expect(copied, isEmpty);
      expect(await shareOrCopy('b', share: fails, copy: copy), ShareOutcome.copied);
      expect(copied, ['b']);
      expect(await shareOrCopy('c', share: fails, copy: fails), ShareOutcome.failed);
    });
  });

  group('layout', () {
    final screens = <String, List<Rect>>{
      'start': [UiLayout.play, UiLayout.gear, DebugLayer.versionArea, DebugLayer.hudArea],
      'pause': [UiLayout.carryOn, UiLayout.pauseSettings, DebugLayer.pauseArea, DebugLayer.hudArea],
      'settings': [for (var i = 0; i < UiLayout.settingsRows; i++) UiLayout.settingsRow(i), UiLayout.done],
      'game over': [UiLayout.playAgain, UiLayout.share.inflate(10), DebugLayer.hudArea],
    };

    test('nothing that can be pressed overlaps anything else on its screen', () {
      screens.forEach((name, rects) {
        for (var i = 0; i < rects.length; i++) {
          for (var j = i + 1; j < rects.length; j++) {
            expect(rects[i].overlaps(rects[j]), isFalse, reason: '$name: ${rects[i]} and ${rects[j]}');
          }
        }
      });
    });

    test('every button is inside the box and big enough for a thumb', () {
      final buttons = [
        UiLayout.play,
        UiLayout.gear,
        UiLayout.carryOn,
        UiLayout.pauseSettings,
        UiLayout.done,
        UiLayout.playAgain,
        UiLayout.share,
        for (var i = 0; i < UiLayout.settingsRows; i++) UiLayout.settingsRow(i),
      ];
      for (final r in buttons) {
        expect(r.height, greaterThanOrEqualTo(UiLayout.minTouch), reason: '$r');
        expect(r.width, greaterThanOrEqualTo(UiLayout.minTouch), reason: '$r');
        // Room below for the button's underside and shadow.
        expect(UiLayout.box.contains(r.topLeft) && r.bottom + 24 <= UiLayout.box.bottom, isTrue, reason: '$r');
        expect(r.right, lessThanOrEqualTo(UiLayout.box.right - 8), reason: '$r');
      }
    });

    test('panels hold their buttons, and switches sit inside their rows', () {
      for (final r in [UiLayout.carryOn, UiLayout.pauseSettings]) {
        expect(UiLayout.pauseCard.deflate(8).contains(r.topLeft), isTrue);
        expect(UiLayout.pauseCard.deflate(8).contains(r.bottomRight), isTrue);
      }
      expect(UiLayout.settingsCard.deflate(8).contains(UiLayout.done.topLeft), isTrue);
      expect(UiLayout.settingsCard.deflate(8).contains(UiLayout.done.bottomRight.translate(0, 12)), isTrue);
      for (var i = 0; i < UiLayout.settingsRows; i++) {
        final row = UiLayout.settingsRow(i), sw = UiLayout.settingsSwitch(i);
        expect(UiLayout.settingsCard.deflate(8).contains(row.topLeft), isTrue);
        expect(UiLayout.settingsCard.deflate(8).contains(row.bottomRight), isTrue);
        expect(row.deflate(8).contains(sw.topLeft) && row.deflate(8).contains(sw.bottomRight), isTrue);
      }
    });

    test('the HUD regions others draw in are where they were', () {
      expect(SimView.meterBar, const Rect.fromLTWH(16, 50, 390, 22));
      expect(SimView.batteryBar, const Rect.fromLTWH(418, 50, 106, 22));
      expect(DebugLayer.pauseArea, const Rect.fromLTRB(112, 8, 148, 44));
      // The results screen keeps clear of the top row.
      expect(UiLayout.resultsCard.top, greaterThan(b.hudHeight));
    });
  });

  group('teaching', () {
    test('each line waits for the player to do the thing', () {
      final t = Teaching();
      expect(t.step, TeachStep.move);
      // Standing still for a long time teaches nothing.
      for (var i = 0; i < 600; i++) {
        t.update(dt, 0);
      }
      expect(t.step, TeachStep.move);
      // Walking does.
      for (var i = 0; i < 60; i++) {
        t.update(dt, 3);
      }
      expect(t.step, TeachStep.torch);

      // The torch line stays until the torch has fired, and long enough to read.
      for (var i = 0; i < 600; i++) {
        t.update(dt, 0);
      }
      expect(t.step, TeachStep.torch);
      t.event(SimEvent.shoot);
      t.update(dt, 0);
      expect(t.step, TeachStep.collect);

      t.update(dt, 0);
      expect(t.step, TeachStep.collect);
      t.event(SimEvent.unitPickup);
      t.update(dt, 0);
      expect(t.step, TeachStep.collect, reason: 'a new line is shown for a moment at least');
      for (var i = 0; i < Teaching.minShow * 60 + 2; i++) {
        t.update(dt, 0);
      }
      expect(t.step, TeachStep.fill);

      // Only a full meter ends it.
      for (var i = 0; i < 2000; i++) {
        t.update(dt, 5);
      }
      expect(t.step, TeachStep.fill);
      expect(t.done, isFalse);
      t.event(SimEvent.meterFull);
      expect(t.done, isTrue);
    });

    test('things done early still count, but every line gets its moment', () {
      final t = Teaching()
        ..event(SimEvent.shoot)
        ..event(SimEvent.unitPickup);
      t.update(dt, 500);
      expect(t.step, TeachStep.move);
      var seen = <TeachStep>{};
      for (var i = 0; i < 60 * 8; i++) {
        t.update(dt, 0);
        seen.add(t.step);
      }
      expect(seen, containsAll([TeachStep.move, TeachStep.torch, TeachStep.collect, TeachStep.fill]));
      expect(t.step, TeachStep.fill);
    });

    test('a full meter ends the teaching from any line, and reset starts it again', () {
      final t = Teaching()..event(SimEvent.meterFull);
      expect(t.done, isTrue);
      t.update(dt, 100);
      expect(t.done, isTrue);
      t.reset();
      expect(t.step, TeachStep.move);
      expect(t.shown, 0);
    });

    test('there are words for every line, different on a computer where they must be', () {
      for (final step in TeachStep.values) {
        final phone = Teaching.words(step, computer: false), computer = Teaching.words(step, computer: true);
        expect(phone.isEmpty, step == TeachStep.done);
        expect(phone.length, lessThanOrEqualTo(42));
        expect(computer.length, lessThanOrEqualTo(42));
      }
      expect(Teaching.words(TeachStep.move, computer: true), isNot(Teaching.words(TeachStep.move, computer: false)));
      expect(Teaching.words(TeachStep.move, computer: false).toLowerCase(), isNot(contains('key')));
    });
  });

  group('kit', () {
    test('a button reports a press once, a moment after it lands', () {
      final button = UiButton(UiLayout.play);
      expect(button.update(dt), isFalse);
      button.press();
      expect(button.sink, closeTo(0, 1e-9));
      var fired = 0;
      var deepest = 0.0;
      for (var i = 0; i < 30; i++) {
        if (button.update(dt)) fired++;
        if (button.sink > deepest) deepest = button.sink;
      }
      expect(fired, 1);
      expect(deepest, greaterThan(0.8), reason: 'the face is seen going down');
      expect(button.sink, 0);
      expect(button.hit(UiLayout.play.center.dx, UiLayout.play.center.dy), isTrue);
      expect(button.hit(UiLayout.play.left - 1, UiLayout.play.center.dy), isFalse);
    });

    test('a cancelled press is never reported', () {
      final button = UiButton(UiLayout.play)
        ..press()
        ..cancel();
      for (var i = 0; i < 30; i++) {
        expect(button.update(dt), isFalse);
      }
    });

    test('popping in starts at nothing and ends at full size', () {
      expect(popIn(-1), 0);
      expect(popIn(0), 0);
      expect(popIn(1), 1);
      expect(popIn(5), 1);
      expect(popIn(0.8), greaterThan(1), reason: 'it overshoots a little');
      expect(easeOut(0), 0);
      expect(easeOut(1), 1);
    });

    test('a switch slides to where it should be', () {
      final s = UiSwitch(UiLayout.settingsSwitch(0))..snap(false);
      for (var i = 0; i < 60; i++) {
        s.update(dt, true);
      }
      expect(s.at, 1);
    });
  });

  group('the logo', () {
    test('a letter stutters on like a bulb, unless the player asked for calm', () {
      expect(TitleLogo.lit(0.9, 1, calm: false), isFalse);
      expect(TitleLogo.lit(1.02, 1, calm: false), isTrue);
      expect(TitleLogo.lit(1.08, 1, calm: false), isFalse);
      expect(TitleLogo.lit(3, 1, calm: false), isTrue);
      expect(TitleLogo.lit(0.9, 1, calm: true), isFalse);
      expect(TitleLogo.lit(1.08, 1, calm: true), isTrue);
      expect(TitleLogo.letterStart(1), greaterThan(TitleLogo.letterStart(0)));
    });
  });

  group('the screens', () {
    test('on the start screen only the buttons swallow a tap', () {
      final game = makeGame();
      final ui = uiOf(game);
      expect(tapLayers(game, const Offset(270, 560)), isFalse, reason: 'a tap anywhere else starts the run');
      expect(tapLayers(game, UiLayout.play.center), isTrue);
      expect(tapLayers(game, UiLayout.gear.center), isTrue);
      expect(ui.settingsOpen, isFalse, reason: 'the press shows first');
      for (var i = 0; i < 12; i++) {
        ui.update(dt, game.view);
      }
      expect(ui.settingsOpen, isTrue);
    });

    test('the Play button starts one run', () {
      final game = makeGame();
      final ui = uiOf(game);
      expect(tapLayers(game, UiLayout.play.center), isTrue);
      expect(game.sim.phase, Phase.ready);
      for (var i = 0; i < 30; i++) {
        ui.update(dt, game.view);
        game.update(dt);
      }
      expect(game.sim.phase, Phase.dark);
      expect(game.sim.night, 1);
    });

    test('the open settings panel swallows every tap, and its switches save at once', () {
      final game = makeGame();
      final ui = uiOf(game)..openSettings(game.view);
      final s = game.settings;
      for (final at in [const Offset(5, 5), const Offset(270, 200), UiLayout.play.center, const Offset(530, 950)]) {
        expect(ui.tap(game.view, at.dx, at.dy), isTrue);
      }
      expect(game.sim.phase, Phase.ready);
      expect([s.music, s.sound, s.vibration, s.calm], [true, true, true, false]);
      for (var i = 0; i < UiLayout.settingsRows; i++) {
        final c = UiLayout.settingsSwitch(i).center;
        ui.tap(game.view, c.dx, c.dy);
      }
      expect([s.music, s.sound, s.vibration, s.calm], [false, false, false, true]);
      // The label end of a row works as well as the switch.
      final row = UiLayout.settingsRow(0);
      ui.tap(game.view, row.left + 20, row.center.dy);
      expect(s.music, isTrue);

      ui.tap(game.view, UiLayout.done.center.dx, UiLayout.done.center.dy);
      for (var i = 0; i < 12; i++) {
        ui.update(dt, game.view);
      }
      expect(ui.settingsOpen, isFalse);
    });

    test('the settings panel closes if a key starts the run under it', () {
      final game = makeGame();
      final ui = uiOf(game)..openSettings(game.view);
      game.sim.startRun();
      ui.update(dt, game.view);
      expect(ui.settingsOpen, isFalse);
    });

    test('the pause screen swallows every tap; only Carry on carries on', () {
      final game = makeGame();
      final ui = uiOf(game);
      game.sim.startRun();
      game.togglePause();
      expect(ui.tap(game.view, 270, 800), isTrue);
      expect(ui.tap(game.view, 20, 200), isTrue);
      for (var i = 0; i < 12; i++) {
        ui.update(dt, game.view);
      }
      expect(game.runPaused, isTrue);
      expect(ui.tap(game.view, UiLayout.pauseSettings.center.dx, UiLayout.pauseSettings.center.dy), isTrue);
      for (var i = 0; i < 12; i++) {
        ui.update(dt, game.view);
      }
      expect(ui.settingsOpen, isTrue);
      expect(game.runPaused, isTrue);
      ui.tap(game.view, UiLayout.done.center.dx, UiLayout.done.center.dy);
      for (var i = 0; i < 12; i++) {
        ui.update(dt, game.view);
      }
      expect(ui.settingsOpen, isFalse);
      expect(ui.tap(game.view, UiLayout.carryOn.center.dx, UiLayout.carryOn.center.dy), isTrue);
      for (var i = 0; i < 12; i++) {
        ui.update(dt, game.view);
      }
      expect(game.runPaused, isFalse);
    });

    test('game over records the result and knows a new best before it is recorded', () {
      final game = makeGame();
      final ui = uiOf(game);
      final sim = game.sim..startRun();
      sim.score = 120;
      sim.nightsSurvived = 2;
      endRun(sim, game.view);
      expect(ui.newBest, isTrue);
      expect(game.settings.best, 120);
      expect(game.settings.bestNights, 2);

      sim.startRun();
      sim.score = 80;
      endRun(sim, game.view);
      expect(ui.newBest, isFalse);
      expect(game.settings.best, 120);
    });

    test('sharing copies when it must, says so, and never starts a run', () async {
      final game = makeGame();
      final ui = uiOf(game);
      final sim = game.sim..startRun();
      sim.nightsSurvived = 3;
      endRun(sim, game.view);
      final sent = <String>[];
      ui.sharer = (text) async {
        sent.add(text);
        return ShareOutcome.copied;
      };
      final c = UiLayout.share.center;
      // Too soon after the fall: nothing can be pressed yet.
      expect(ui.tap(game.view, c.dx, c.dy), isTrue);
      expect(sent, isEmpty);
      sim.phaseTime = b.gameOverLock + 0.1;
      expect(ui.tap(game.view, c.dx, c.dy), isTrue);
      // The share happens when the finger lifts.
      liftFinger();
      await Future<void>.delayed(Duration.zero);
      expect(sent, [shareText(3)]);
      expect(ui.shareLabel, 'Copied!');
      expect(sim.phase, Phase.gameOver);
      for (var i = 0; i < 60 * 3; i++) {
        ui.update(dt, game.view);
      }
      expect(ui.shareLabel, 'SHARE');

      // A sharer that blows up is survived too.
      ui.sharer = (text) => throw StateError('broken');
      ui.tap(game.view, c.dx, c.dy);
      liftFinger();
      await Future<void>.delayed(Duration.zero);
      expect(ui.shareLabel, 'Not shared');
      expect(sim.phase, Phase.gameOver);
    });

    test('Play Again restarts with one tap, and a tap elsewhere is left to the game', () {
      final game = makeGame();
      final ui = uiOf(game);
      final sim = game.sim..startRun();
      endRun(sim, game.view);
      sim.phaseTime = b.gameOverLock + 0.1;
      expect(ui.tap(game.view, 270, 620), isFalse);
      final c = UiLayout.playAgain.center;
      expect(ui.tap(game.view, c.dx, c.dy), isTrue);
      for (var i = 0; i < 30 && sim.phase == Phase.gameOver; i++) {
        ui.update(dt, game.view);
        game.update(dt);
      }
      expect(sim.phase, Phase.dark);
      expect(sim.score, 0);
    });

    test('the start screen camera is back in its place the moment a run starts', () {
      final game = makeGame();
      final ui = uiOf(game);
      for (var i = 0; i < 120; i++) {
        game.view.time += dt;
        ui.update(dt, game.view);
      }
      final cam = game.view.cam;
      expect(cam.targetX != 270 || cam.targetY != 540, isTrue, reason: 'it wanders on the start screen');
      game.sim.startRun();
      ui.lights(game.view.lightList, game.view);
      expect(cam.targetX, 270);
      expect(cam.targetY, 540);
      for (var i = 0; i < 120; i++) {
        game.view.time += dt;
        ui.update(dt, game.view);
        expect(cam.targetX, 270);
        expect(cam.targetY, 540);
      }
    });

    test('the teaching ends for good when the meter first fills', () {
      final game = makeGame();
      final ui = uiOf(game);
      final sim = game.sim..startRun();
      for (final e in sim.events) {
        game.view.event(e);
      }
      expect(game.settings.taught, isFalse);
      expect(ui.teaching.step, TeachStep.move);
      game.view.event(SimEvent.meterFull);
      expect(game.settings.taught, isTrue);
    });
  });

  testWidgets('every screen draws without trouble', (tester) async {
    final game = makeGame();
    final ui = uiOf(game);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    void frames(int n) {
      for (var i = 0; i < n; i++) {
        game.view.time += dt;
        ui.update(dt, game.view);
        ui.hud(canvas, game.view);
        ui.overlay(canvas, game.view);
      }
    }

    game.settings.best = 300;
    game.settings.bestNights = 1;
    frames(200);
    ui.openSettings(game.view);
    frames(5);
    game.sim.startRun();
    for (final e in game.sim.events) {
      game.view.event(e);
    }
    frames(400);
    game.sim.heal(1);
    game.sim.hearts = 1;
    game.sim.fillMeter();
    frames(30);
    game.togglePause();
    frames(5);
    game.togglePause();
    game.sim.score = 4321;
    game.sim.nightsSurvived = 7;
    endRun(game.sim, game.view);
    for (var i = 0; i < 180; i++) {
      game.sim.phaseTime += dt;
      frames(1);
    }
    expect(ui.newBest, isTrue);
    recorder.endRecording().dispose();
    expect(tester.takeException(), isNull);
  });
}
