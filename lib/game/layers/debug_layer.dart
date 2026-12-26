import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import '../up_nepa_game.dart';
import 'view_layer.dart';

/// Counts quick taps: [tap] returns true on the tap that makes [needed] taps
/// inside [window] seconds, and then starts again from nothing.
class TapCounter {
  TapCounter({this.needed = b.debugTapCount, this.window = b.debugTapWindow})
    : _times = Float64List(needed)..fillRange(0, needed, double.negativeInfinity);

  final int needed;
  final double window;

  // The last [needed] tap times, oldest overwritten first.
  final Float64List _times;
  int _next = 0;

  bool tap(double now) {
    _times[_next] = now;
    _next = (_next + 1) % needed;
    if (recent(now) < needed) return false;
    reset();
    return true;
  }

  /// How many taps so far are still inside the window at time [now].
  int recent(double now) {
    var n = 0;
    for (var i = 0; i < needed; i++) {
      if (now - _times[i] <= window) n++;
    }
    return n;
  }

  void reset() => _times.fillRange(0, needed, double.negativeInfinity);
}

/// Remembers the length of the latest frames, to report a smoothed frame rate
/// and the worst recent frame.
class FrameMeter {
  FrameMeter({this.fpsWindow = b.debugFpsWindow, this.worstWindow = b.debugWorstWindow, int capacity = 256})
    : _dt = Float64List(capacity);

  final double fpsWindow, worstWindow;
  final Float64List _dt;
  int _next = 0, _count = 0;

  /// Filled in by [measure].
  double fps = 0, worstMs = 0;

  /// Record one rendered frame that took [dt] seconds.
  void add(double dt) {
    if (dt <= 0) return;
    _dt[_next] = dt;
    _next = (_next + 1) % _dt.length;
    if (_count < _dt.length) _count++;
  }

  /// Work out [fps] over the last [fpsWindow] seconds and [worstMs] over the
  /// last [worstWindow] seconds.
  void measure() {
    var age = 0.0, sum = 0.0, worst = 0.0;
    var frames = 0;
    for (var i = 1; i <= _count; i++) {
      final dt = _dt[(_next - i) % _dt.length];
      if (age < fpsWindow) {
        sum += dt;
        frames++;
      }
      if (age >= worstWindow) break;
      if (dt > worst) worst = dt;
      age += dt;
    }
    fps = sum > 0 ? frames / sum : 0;
    worstMs = worst * 1000;
  }
}

enum _Action { nightDown, nightUp, go, boss, upNepa, god, heart, hide }

class _Button {
  _Button(this.action, this.label, double left, double top, double width)
    : rect = Rect.fromLTWH(left, top, width, DebugLayer.buttonHeight) {
    shape = RRect.fromRectAndRadius(
      Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom - 4),
      const Radius.circular(10),
    );
    under = RRect.fromRectAndRadius(rect, const Radius.circular(10));
    centre = Vector2(rect.center.dx, rect.center.dy - 2);
  }

  final _Action action;
  String label;
  final Rect rect;
  late final RRect shape, under;
  late final Vector2 centre;
}

/// The hidden debug display (tap the version number five times), and the
/// pause button for touch players.
class DebugLayer extends ViewLayer {
  /// True while the debug display is showing.
  bool on = false;

  /// The night the "GO" button jumps to.
  int chosenNight = 1;

  final TapCounter taps = TapCounter();
  final FrameMeter frames = FrameMeter();

  // ── Layout, in world units ────────────────────────────────────────────────
  /// The version number on the start screen.
  static const Rect versionArea = Rect.fromLTRB(170, 900, 370, 960);

  /// Over the "NIGHT n" text in the HUD, so the display opens mid-run.
  static const Rect hudArea = Rect.fromLTRB(200, 8, 340, 44);

  /// The pause button as drawn, between the hearts and the night number.
  static const Rect pauseArea = Rect.fromLTRB(112, 8, 148, 44);

  /// Where a press counts as the pause button: a good deal bigger than the
  /// drawing, so a thumb in a hurry finds it.
  static const Rect pauseHit = Rect.fromLTRB(100, 0, 160, 56);

  static const Rect panel = Rect.fromLTRB(0, b.debugPanelTop, b.worldWidth, b.worldHeight);
  static const double buttonHeight = 44;
  static const double _row1 = b.debugPanelTop + 58, _row2 = _row1 + buttonHeight + 6;

  final List<_Button> _buttons = [
    _Button(_Action.nightDown, 'N-', 8, _row1, 64),
    _Button(_Action.nightUp, 'N+', 128, _row1, 64),
    _Button(_Action.go, 'GO', 200, _row1, 64),
    _Button(_Action.boss, 'BOSS', 272, _row1, 80),
    _Button(_Action.upNepa, 'UP NEPA', 360, _row1, 172),
    _Button(_Action.god, 'GOD OFF', 8, _row2, 168),
    _Button(_Action.heart, '+HEART', 184, _row2, 168),
    _Button(_Action.hide, 'HIDE', 360, _row2, 172),
  ];

  final TextPaint _text = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: Color(0xFFFFFFFF), fontSize: 13.5),
  );
  final TextPaint _buttonText = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: Color(0xFFFFFFFF), fontSize: 17),
  );
  final Vector2 _line1 = Vector2(10, b.debugPanelTop + 5);
  final Vector2 _line2 = Vector2(10, b.debugPanelTop + 22);
  final Vector2 _line3 = Vector2(10, b.debugPanelTop + 39);
  final Vector2 _nightPos = Vector2(100, _row1 + buttonHeight / 2);
  // The pause button: a small chunky key, in the style of the menus.
  final RRect _pauseEdge = RRect.fromRectAndRadius(pauseArea, const Radius.circular(11));
  final RRect _pauseUnder = RRect.fromRectAndRadius(pauseArea.deflate(2.5), const Radius.circular(9));
  final RRect _pauseFace = RRect.fromRectAndRadius(
    Rect.fromLTRB(pauseArea.left + 2.5, pauseArea.top + 2.5, pauseArea.right - 2.5, pauseArea.bottom - 6.5),
    const Radius.circular(9),
  );
  final RRect _pauseShine = RRect.fromRectAndRadius(
    Rect.fromLTRB(pauseArea.left + 5.5, pauseArea.top + 5, pauseArea.right - 5.5, pauseArea.top + 14),
    const Radius.circular(5),
  );
  static final RRect _barLeft = RRect.fromRectAndRadius(
    Rect.fromLTWH(pauseArea.center.dx - 7.5, pauseArea.center.dy - 9.5, 5.5, 15),
    const Radius.circular(2),
  );
  static final RRect _barRight = _barLeft.shift(const Offset(9.5, 0));

  /// Seconds since the pause button was last pressed, for its pressed look.
  double _pausePressed = 9;
  final Path _playIcon = Path()
    ..moveTo(pauseArea.center.dx - 5, pauseArea.center.dy - 10)
    ..lineTo(pauseArea.center.dx + 8, pauseArea.center.dy - 2)
    ..lineTo(pauseArea.center.dx - 5, pauseArea.center.dy + 6)
    ..close();

  String _s1 = '', _s2 = '', _s3 = '', _nightLabel = '1';
  double _clock = 0, _textAge = double.infinity;

  /// Where the little tap dots are drawn: under the area that was tapped.
  double _dotY = 0;

  /// Show or hide the debug display.
  void toggle() {
    on = !on;
    _textAge = double.infinity;
  }

  /// Move the chosen night by [by], staying inside 1 to [b.debugMaxNight].
  void changeNight(int by) {
    chosenNight = (chosenNight + by).clamp(1, b.debugMaxNight);
    _nightLabel = '$chosenNight';
  }

  @override
  void update(double dt, SimView v) => advance(dt);

  /// Move the clock on. Apart from [update] so it can be tested without a view.
  void advance(double dt) {
    // Called once per rendered frame, even while the run is paused.
    _clock += dt;
    _pausePressed += dt;
    frames.add(dt);
    if (on) _textAge += dt;
  }

  static bool _playing(GameSim sim) => sim.phase != Phase.ready && sim.phase != Phase.gameOver;

  /// The panel steps aside while the upgrade cards are up: it would cover
  /// the third card and swallow its tap. It comes back after the pick.
  bool panelShowing(GameSim sim) => on && !sim.choosing;

  // ── Taps ──────────────────────────────────────────────────────────────────

  @override
  bool tap(SimView v, double x, double y) => tapAt(v.sim, x, y, v.game.togglePause, act: v.game.debugAct);

  /// The tap handling, apart from the game so it can be tested. A button
  /// that changes the rules does so through [act], so the game can pass on
  /// what it sets off; without [act] the change is simply made.
  bool tapAt(
    GameSim sim,
    double x,
    double y,
    void Function() togglePause, {
    void Function(void Function() action)? act,
  }) {
    final at = Offset(x, y);
    if (panelShowing(sim) && panel.contains(at)) {
      for (final button in _buttons) {
        if (button.rect.contains(at)) {
          _press(button.action, sim, act ?? _atOnce);
          break;
        }
      }
      // The panel's background swallows taps too, so they do not move the player.
      return true;
    }
    if (_playing(sim) && pauseHit.contains(at)) {
      _pausePressed = 0;
      togglePause();
      return true;
    }
    final version = sim.phase == Phase.ready && versionArea.contains(at);
    if (version || hudArea.contains(at)) {
      _dotY = version ? versionArea.top + 4 : hudArea.bottom + 2;
      if (taps.tap(_clock)) toggle();
      // During play the tap is counted but not swallowed, so a thumb that
      // lands on the night number still moves the player. Outside play it is
      // swallowed, so the secret taps do not start a run.
      return !_playing(sim);
    }
    return false;
  }

  static void _atOnce(void Function() action) => action();

  void _press(_Action action, GameSim sim, void Function(void Function() action) act) {
    switch (action) {
      case _Action.nightDown:
        changeNight(-1);
      case _Action.nightUp:
        changeNight(1);
      case _Action.go:
        act(() => sim.debugSkipToNight(chosenNight));
      case _Action.boss:
        act(() {
          sim.debugSkipToNight(b.debugBossNight);
          sim.fillMeter();
        });
      case _Action.upNepa:
        act(sim.debugUpNepa);
      case _Action.god:
        act(() => sim.invincible = !sim.invincible);
      case _Action.heart:
        act(() => sim.heal(1));
      case _Action.hide:
        on = false;
    }
    _textAge = double.infinity;
  }

  // ── Drawing ───────────────────────────────────────────────────────────────

  @override
  void hud(Canvas canvas, SimView v) {
    if (!_playing(v.sim)) return;
    v.fill.color = inkBlue;
    canvas.drawRRect(_pauseEdge, v.fill);
    v.fill.color = panelDeep;
    canvas.drawRRect(_pauseUnder, v.fill);
    // The face sinks for a moment when pressed.
    final sink = _pausePressed < 0.14 ? 3.0 : 0.0;
    canvas.save();
    canvas.translate(0, sink);
    v.fill.color = panelLight;
    canvas.drawRRect(_pauseFace, v.fill);
    v.fill.color = const Color(0xFF4254B0);
    canvas.drawRRect(_pauseShine, v.fill);
    v.fill.color = cream;
    if (v.game.runPaused) {
      canvas.drawPath(_playIcon, v.fill);
    } else {
      canvas.drawRRect(_barLeft, v.fill);
      canvas.drawRRect(_barRight, v.fill);
    }
    canvas.restore();
  }

  @override
  void overlay(Canvas canvas, SimView v) {
    final dots = taps.recent(_clock);
    if (!on && dots == 0) return;

    // One dot per tap of the secret gesture, so the tester sees it register.
    v.fill.color = warmYellow;
    for (var i = 0; i < dots; i++) {
      canvas.drawCircle(Offset(b.worldWidth / 2 + (i - (dots - 1) / 2) * 9, _dotY), 2.5, v.fill);
    }
    final sim = v.sim;
    if (!panelShowing(sim)) return;
    if (_textAge >= b.debugTextRefresh) {
      _textAge = 0;
      _writeText(sim);
    }
    v.fill.color = const Color(0xE6060920);
    canvas.drawRect(panel, v.fill);
    v.fill.color = const Color(0xFF34449A);
    canvas.drawRect(Rect.fromLTWH(panel.left, panel.top, panel.width, 2), v.fill);
    _text.render(canvas, _s1, _line1);
    _text.render(canvas, _s2, _line2);
    _text.render(canvas, _s3, _line3);
    _buttonText.render(canvas, _nightLabel, _nightPos, anchor: Anchor.center);
    for (final button in _buttons) {
      final lit = button.action == _Action.god && sim.invincible;
      v.fill.color = lit ? const Color(0xFF1B5235) : panelDeep;
      canvas.drawRRect(button.under, v.fill);
      v.fill.color = lit ? const Color(0xFF2E7D4F) : panelLight;
      canvas.drawRRect(button.shape, v.fill);
      _buttonText.render(canvas, button.label, button.centre, anchor: Anchor.center);
    }
  }

  void _writeText(GameSim sim) {
    frames.measure();
    var bolts = 0, units = 0, sparks = 0;
    for (final s in sim.bolts) {
      if (s.active) bolts++;
    }
    for (final u in sim.units) {
      if (u.active) units++;
    }
    for (final s in sim.sparks) {
      if (s.active) sparks++;
    }
    _s1 = 'fps ${frames.fps.toStringAsFixed(0)}   worst ${frames.worstMs.toStringAsFixed(1)} ms   build $buildLabel';
    _s2 =
        'enemies ${sim.activeEnemies}/${sim.enemyCap}/${sim.enemies.length}   bolts $bolts   '
        'units $units   sparks $sparks';
    _s3 =
        '${sim.phase.name}   night ${sim.night}   battery ${(sim.battery * 100).round()}%   '
        'hearts ${sim.hearts}   meter ${sim.meter}/${sim.meterTarget}';
    for (final button in _buttons) {
      if (button.action == _Action.god) button.label = sim.invincible ? 'GOD ON' : 'GOD OFF';
    }
    _nightLabel = '$chosenNight';
  }

  /// Fair warning for whoever changes the layout: the pause button and the
  /// secret tap area must never overlap.
  static bool get layoutIsSound =>
      !pauseHit.overlaps(hudArea) &&
      pauseHit.contains(pauseArea.topLeft) &&
      pauseHit.contains(pauseArea.bottomRight) &&
      math.min(pauseHit.width, pauseHit.height) >= 56;
}
