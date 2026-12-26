import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../actors/actor_math.dart';
import '../actors/player_model.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

/// The player and the torch.
class PlayerLayer extends ViewLayer {
  static const Color _shadow = Color(0x34000010);
  static const Color _shadowCore = Color(0x40000010);
  static const Color _dust = Color(0xFF9AA3C7);

  final PlayerModel _model = PlayerModel();

  @override
  void update(double dt, SimView v) {
    final sim = v.sim;
    _model.update(dt, sim);
    if (_model.footfall && _model.run > 0.6 && sim.phase != Phase.ready) {
      // A little dust at each running step.
      v.fx.add(
        sim.px - _model.vx * 0.03,
        sim.py - _model.vy * 0.03,
        1.5,
        -_model.vx * 0.12,
        -_model.vy * 0.12,
        22,
        _dust,
        life: 0.3,
        size: 3,
        gravity: -10,
        drag: 3,
        glow: 0,
      );
    }
  }

  @override
  void event(SimEvent e, SimView v) {
    switch (e) {
      case SimEvent.shoot:
        _model.shot();
      case SimEvent.playerHit:
        _model.hit();
      default:
    }
  }

  @override
  void lights(Lights l, SimView v) {
    final sim = v.sim;
    if (sim.phase == Phase.ready) return;
    l.point(sim.px, sim.py, b.playerGlowRadius);
    l.beam(sim.px, sim.py, sim.aim, sim.beamLength, sim.beamHalfAngle, sim.beamBrightness);
  }

  @override
  void ground(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (sim.phase == Phase.ready) return;
    // Smaller while up in the air, wider once sitting on the ground.
    final r = (13 - _model.air * 0.25 + 4 * _model.sit).clamp(6.0, 18.0) * actorScale;
    final at = Offset(sim.px + math.cos(_model.yaw) * 5 * _model.sit, sim.py + math.sin(_model.yaw) * 5 * _model.sit);
    v.fill.color = _shadow;
    canvas.drawCircle(at, r * 1.25, v.fill);
    v.fill.color = _shadowCore;
    canvas.drawCircle(at, r * 0.85, v.fill);
  }

  @override
  void build(Scene3 s, SimView v) {
    if (v.sim.phase == Phase.ready) return;
    _model.draw(s, v.sim, v.time, calm: v.settings.calm);
  }
}
