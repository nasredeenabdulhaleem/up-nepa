import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

/// Light and effects: the beam, bolts of light, units, sparks, warnings and
/// the wave of light.
class FxLayer extends ViewLayer {
  static const Color _warn = Color(0xFFFF5A3D);
  static const Color _warnFaint = Color(0x33FF5A3D);
  static const Color _warnLine = Color(0x40FF5A3D);
  static const Color _warnFill = Color(0x73FF5A3D);
  static const Color _warnLineFill = Color(0x99FF5A3D);
  static const Offset _middle = Offset(b.worldWidth / 2, b.worldHeight / 2);

  @override
  void event(SimEvent e, SimView v) {
    if (e == SimEvent.upNepa) v.punchIn(v.sim.hugeUpNepa ? 1.4 : 1);
  }

  @override
  void lights(Lights l, SimView v) {
    if (v.sim.phase == Phase.wave) l.wave(_middle.dx, _middle.dy, v.sim.waveRadius);
  }

  /// Warnings are drawn on top of the darkness: an attack must never come
  /// out of nowhere. The shape fills up as the attack gets closer.
  @override
  void groundGlow(Canvas canvas, SimView v) {
    final sim = v.sim;
    for (final t in sim.telegraphs) {
      if (!t.active) continue;
      final share = (t.age / t.duration).clamp(0.0, 1.0);
      if (t.line) {
        v.stroke
          ..color = _warnLine
          ..strokeWidth = t.size
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(t.x, t.y), Offset(t.x2, t.y2), v.stroke);
        v.stroke.color = _warnLineFill;
        canvas.drawLine(
          Offset(t.x, t.y),
          Offset(t.x + (t.x2 - t.x) * share, t.y + (t.y2 - t.y) * share),
          v.stroke,
        );
        v.stroke.strokeCap = StrokeCap.butt;
      } else {
        v.fill.color = _warnFaint;
        canvas.drawCircle(Offset(t.x, t.y), t.size, v.fill);
        v.fill.color = _warnFill;
        canvas.drawCircle(Offset(t.x, t.y), t.size * share, v.fill);
        v.stroke
          ..color = _warn
          ..strokeWidth = 3;
        canvas.drawCircle(Offset(t.x, t.y), t.size, v.stroke);
      }
    }
    if (sim.phase == Phase.wave) {
      v.stroke
        ..color = const Color(0xFFFFF6C8)
        ..strokeWidth = 14;
      canvas.drawCircle(_middle, sim.waveRadius, v.stroke);
    }
  }

  @override
  void build(Scene3 s, SimView v) {
    final sim = v.sim;
    s.glow = 1;
    for (final bolt in sim.bolts) {
      if (!bolt.active) continue;
      s.ribbon(bolt.x, bolt.y, 22, bolt.x - bolt.vx * 0.03, bolt.y - bolt.vy * 0.03, 22, 6, warmYellow,
          end: const Color(0x00FFD45A));
    }
    for (final p in sim.sparks) {
      if (!p.active) continue;
      s.disc(p.x, p.y, 12, p.radius * 1.8, const Color(0x88FF8A3D), edge: const Color(0x00FF8A3D));
      s.disc(p.x, p.y, 12, p.radius, const Color(0xFFFF8A3D));
      s.disc(p.x, p.y, 12, p.radius * 0.5, const Color(0xFFFFF6C8));
    }
    for (final u in sim.units) {
      if (!u.active) continue;
      // Blink before vanishing.
      final left = b.unitLifetime - u.age;
      if (left < 3 && (u.age * 8).floor().isOdd) continue;
      final z = 12 + math.sin(v.time * 6 + u.x) * 3;
      s.disc(u.x, u.y, z, 13, const Color(0x55FFD45A), edge: const Color(0x00FFD45A));
      s.disc(u.x, u.y, z, 7, warmYellow, sides: 4);
    }
    s.resetMaterial();
  }

  final Vector2 _zero = Vector2.zero();

  /// The big title of the UP NEPA! moment: pops in, then settles.
  @override
  void overlay(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (sim.phase != Phase.wave && sim.phase != Phase.bright) return;
    if (v.game.runPaused) return;
    final t = sim.phase == Phase.wave ? sim.phaseTime : b.waveTime + sim.phaseTime;
    if (t >= 2.6) return;
    final pop = 1 + 0.5 * math.max(0, 1 - t / 0.25);
    canvas.save();
    canvas.translate(b.worldWidth / 2, 400);
    canvas.scale(pop);
    v.titleText.render(canvas, 'UP NEPA!', _zero, anchor: Anchor.center);
    canvas.restore();
  }
}
