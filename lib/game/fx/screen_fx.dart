import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui';

import '../../rules/sim.dart';
import '../sim_view.dart';
import 'fx_math.dart';

/// How the player is doing, told by a soft coloured rim round the edge of the
/// screen: never over the middle, where the play is, and never flashing.
///
///  * red, short: a heart was lost;
///  * dark red, slow pulse: one heart left;
///  * green and gold: healed;
///  * gold: the meter is nearly full, UP NEPA! is coming;
///  * night: the dark closing in as a night begins.
class ScreenFx {
  /// The meter share above which the gold rim starts to show.
  static const double nearlyFull = 0.85;

  static const Rect _band = Rect.fromLTRB(0, 0, 1, 1);

  /// A band of colour that is strongest at the edge of the screen (x = 0)
  /// and gone one unit in.
  static Paint _edge(Color color) => Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(1, 0),
      [color, color.withValues(alpha: 0.38), color.withValues(alpha: 0)],
      const [0, 0.4, 1],
    );

  final Paint _red = _edge(const Color(0xFFFF2E3E));
  final Paint _lastHeart = _edge(const Color(0xFF9E0A20));
  final Paint _green = _edge(const Color(0xFF3DDC97));
  final Paint _gold = _edge(const Color(0xFFFFC53A));

  // The night closing in is the one rim that reaches towards the middle.
  final Paint _night = Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1.22,
      const [Color(0x0004061A), Color(0x0004061A), Color(0xFF04061A)],
      const [0, 0.3, 1],
    );

  double _hit = 0, _heal = 0, _close = 0, _full = 0, _low = 0;

  void event(SimEvent e, SimView v) {
    switch (e) {
      case SimEvent.playerHit:
        _hit = 1;
      case SimEvent.heal:
        _heal = 1;
        // A shimmer rising round the player.
        v.fx.burst(
          v.sim.px,
          v.sim.py,
          10,
          9,
          const Color(0xFF7DF0B8),
          speed: 60,
          up: 150,
          life: 0.8,
          size: 3.5,
          gravity: -40,
          spread: 16,
        );
        v.fx.burst(
          v.sim.px,
          v.sim.py,
          10,
          6,
          const Color(0xFFFFE08A),
          speed: 40,
          up: 190,
          life: 0.9,
          size: 3,
          gravity: -40,
          spread: 12,
        );
      case SimEvent.nightStart:
        _close = 1;
      default:
    }
  }

  void update(double dt, SimView v) {
    final sim = v.sim;
    _hit = math.max(0, _hit - dt / 0.55);
    _heal = math.max(0, _heal - dt / 1.0);
    _close = math.max(0, _close - dt / 1.2);
    final dark = sim.phase == Phase.dark;
    final share = sim.meter / sim.meterTarget;
    // Not while a full meter is being held back (the boss fight): the rim is
    // a promise that UP NEPA! is about to come.
    _full = approach(_full, dark && share < 1 ? clamp01((share - nearlyFull) / (1 - nearlyFull)) : 0, 5, dt);
    _low = approach(_low, dark && sim.hearts == 1 ? 1 : 0, 3, dt);
  }

  /// A rim [deep] design units deep along all four edges of the screen.
  void _rim(Canvas canvas, SimView v, Paint paint, double strength, double deep) {
    if (strength <= 0.005) return;
    final s = v.screen;
    paint.color = Color.fromRGBO(255, 255, 255, strength > 1 ? 1 : strength);
    canvas.save();
    canvas.translate(s.left, s.top);
    canvas.save();
    canvas.scale(deep, s.height);
    canvas.drawRect(_band, paint);
    canvas.restore();
    canvas.save();
    canvas.rotate(math.pi / 2);
    canvas.scale(deep, -s.width);
    canvas.drawRect(_band, paint);
    canvas.restore();
    canvas.translate(s.width, s.height);
    canvas.save();
    canvas.scale(-deep, -s.height);
    canvas.drawRect(_band, paint);
    canvas.restore();
    canvas.rotate(-math.pi / 2);
    canvas.scale(deep, -s.width);
    canvas.drawRect(_band, paint);
    canvas.restore();
  }

  /// The dark pressing in from the edges: [press] 0 to 1.
  void _closeIn(Canvas canvas, SimView v, double press) {
    if (press <= 0.005) return;
    final s = v.screen;
    final squeeze = 1 - 0.3 * press;
    _night.color = Color.fromRGBO(255, 255, 255, press);
    canvas.save();
    canvas.translate(s.center.dx, s.center.dy);
    canvas.scale(s.width / 2 * squeeze, s.height / 2 * squeeze);
    // The same picture drawn smaller, filling what is left outside it.
    canvas.drawRect(Rect.fromLTRB(-1 / squeeze, -1 / squeeze, 1 / squeeze, 1 / squeeze), _night);
    canvas.restore();
  }

  /// Drawn over the 3D scene and under the HUD.
  void glow(Canvas canvas, SimView v) {
    final t = v.time;
    // The dark closing in as the night begins, then letting go.
    if (_close > 0) {
      final u = 1 - _close;
      _closeIn(canvas, v, math.sin(math.min(1, u * 1.6) * math.pi / 2) * (1 - smooth((u - 0.45) / 0.55)));
    }
    if (_full > 0) {
      final gold = (0.3 + 0.35 * _full) * math.min(1, _full * 4) * (0.8 + 0.2 * math.sin(t * 3.2));
      _rim(canvas, v, _gold, gold, 54);
    }
    if (_low > 0) _rim(canvas, v, _lastHeart, _low * (0.62 + 0.25 * math.sin(t * 2.4)), 70);
    if (_heal > 0) {
      _rim(canvas, v, _green, 0.55 * _heal * _heal, 84);
      _rim(canvas, v, _gold, 0.45 * math.sin(_heal * math.pi), 50);
    }
    if (_hit > 0) _rim(canvas, v, _red, 0.7 * _hit * _hit, 88);
  }
}
