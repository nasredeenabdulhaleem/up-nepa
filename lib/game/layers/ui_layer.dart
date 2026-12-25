import 'dart:ui';

import 'package:flame/components.dart';

import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../platform.dart';
import '../sim_view.dart';
import '../up_nepa_game.dart';
import 'view_layer.dart';

/// The interface: HUD, the start, pause and game over screens, and the few
/// words that teach the game. Everything here is in the 540 x 960 design box.
class UiLayer extends ViewLayer {
  static const Color _dimSheet = Color(0xB30B1030);
  static const double _cx = b.worldWidth / 2;
  static final RRect _meterShape = RRect.fromRectAndRadius(SimView.meterBar, const Radius.circular(6));

  final Vector2 _nightAt = Vector2(_cx, 26);
  final Vector2 _scoreAt = Vector2(b.worldWidth - 16, 26);
  final Vector2 _stripAt = Vector2(_cx, SimView.stripLineY);
  final Vector2 _at = Vector2.zero();

  // HUD words, rebuilt only when the number behind them changes.
  int _nightShown = -1, _scoreShown = -1, _survivedShown = -1;
  String _nightLabel = '', _scoreLabel = '', _gameOverScore = '', _survivedLabel = '';

  @override
  void event(SimEvent e, SimView v) {
    if (e == SimEvent.gameOver) v.settings.record(v.sim.score, v.sim.nightsSurvived);
  }

  @override
  void hud(Canvas canvas, SimView v) {
    final sim = v.sim;
    v.fill.color = nightBlue;
    canvas.drawRect(Rect.fromLTRB(v.screen.left, v.screen.top, v.screen.right, b.hudHeight), v.fill);
    if (sim.phase == Phase.ready) return;

    for (var i = 0; i < b.playerHearts; i++) {
      v.fill.color = i < sim.hearts ? heartColor : const Color(0xFF3A3F66);
      canvas.drawCircle(Offset(26 + i * 30, 26), 11, v.fill);
    }
    if (sim.night != _nightShown) {
      _nightShown = sim.night;
      // After the first boss the run is in overtime, and the HUD says so.
      _nightLabel = sim.overtime ? 'OVERTIME ${sim.night}' : 'NIGHT ${sim.night}';
    }
    if (sim.score != _scoreShown) {
      _scoreShown = sim.score;
      _scoreLabel = '${sim.score}';
      _gameOverScore = 'Score ${sim.score}';
    }
    v.hudText.render(canvas, _nightLabel, _nightAt, anchor: Anchor.center);
    v.hudText.render(canvas, _scoreLabel, _scoreAt, anchor: Anchor.centerRight);

    // The prepaid meter.
    const bar = SimView.meterBar;
    v.fill.color = const Color(0xFF1D2452);
    canvas.drawRRect(_meterShape, v.fill);
    final lit = sim.phase == Phase.wave || sim.phase == Phase.bright || sim.phase == Phase.fading;
    final share = lit ? 1.0 : sim.meter / sim.meterTarget;
    if (share > 0) {
      v.fill.color = warmYellow;
      canvas.save();
      canvas.clipRRect(_meterShape);
      canvas.drawRect(Rect.fromLTWH(bar.left, bar.top, bar.width * share, bar.height), v.fill);
      canvas.restore();
    }
    v.stroke
      ..color = paleBlue
      ..strokeWidth = 2;
    canvas.drawRRect(_meterShape, v.stroke);
  }

  void _text(Canvas canvas, TextPaint paint, String text, double x, double y) {
    _at.setValues(x, y);
    paint.render(canvas, text, _at, anchor: Anchor.center);
  }

  @override
  void overlay(Canvas canvas, SimView v) {
    final sim = v.sim;
    const cx = _cx;
    final paused = v.game.runPaused && sim.phase != Phase.ready && sim.phase != Phase.gameOver;
    if (paused) {
      // The pause screen stands alone: no title, no cards, no other words
      // underneath it.
      v.fill.color = _dimSheet;
      canvas.drawRect(v.screen, v.fill);
      _text(canvas, v.bigText, 'PAUSED', cx, 420);
      _text(canvas, v.smallText, onComputer ? 'Click, or press P, to carry on' : 'Tap to carry on', cx, 480);
      return;
    }
    switch (sim.phase) {
      case Phase.ready:
        _text(canvas, v.titleText, 'UP NEPA!', cx, 330);
        if (onComputer) {
          _text(canvas, v.wideText, 'CLICK OR PRESS SPACE', cx, 520);
          _text(canvas, v.smallText, 'WASD or arrows to move. Mouse aims.', cx, 580);
        } else {
          _text(canvas, v.bigText, 'TAP TO PLAY', cx, 520);
          _text(canvas, v.smallText, 'Drag to move. The torch aims itself.', cx, 580);
        }
        if (v.settings.best > 0) _text(canvas, v.hudText, 'Best ${v.settings.best}', cx, 640);
        _text(canvas, v.smallText, 'build $buildLabel', cx, b.worldHeight - 30);
      case Phase.dark:
        // One short line in the strip below the HUD. The boss's name and
        // bar use the same place, so nothing is said while it is here.
        if (sim.bossRules.boss != null) break;
        if (sim.night == 1 && sim.phaseTime < 6) {
          v.smallText.render(canvas, 'Collect units. Fill the meter.', _stripAt, anchor: Anchor.center);
        } else if (sim.night == b.bossFirstNight + 1 && sim.phaseTime < 4) {
          v.hudText.render(canvas, 'OVERTIME! How long can you last?', _stripAt, anchor: Anchor.center);
        }
      case Phase.wave:
      case Phase.bright:
        // The big UP NEPA! title belongs to the effects layer.
        final t = sim.phase == Phase.wave ? sim.phaseTime : b.waveTime + sim.phaseTime;
        if (t >= 2.6) v.smallText.render(canvas, 'Breathe…', _stripAt, anchor: Anchor.center);
      case Phase.gameOver:
        v.fill.color = _dimSheet;
        canvas.drawRect(v.screen, v.fill);
        if (sim.nightsSurvived != _survivedShown) {
          _survivedShown = sim.nightsSurvived;
          _survivedLabel = sim.nightsSurvived == 1 ? 'Survived 1 night' : 'Survived ${sim.nightsSurvived} nights';
        }
        _text(canvas, v.bigText, 'THE DARK GOT YOU', cx, 340);
        _text(canvas, v.hudText, _gameOverScore, cx, 420);
        _text(canvas, v.hudText, _survivedLabel, cx, 460);
        if (sim.phaseTime > b.gameOverLock) {
          if (onComputer) {
            _text(canvas, v.wideText, 'CLICK OR PRESS SPACE', cx, 580);
            _text(canvas, v.smallText, 'to play again', cx, 626);
          } else {
            _text(canvas, v.bigText, 'TAP TO PLAY AGAIN', cx, 580);
          }
        }
      default:
        break;
    }
  }
}
