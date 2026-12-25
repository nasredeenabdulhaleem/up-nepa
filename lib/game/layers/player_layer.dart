import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

/// The player and the torch.
class PlayerLayer extends ViewLayer {
  static const Color _body = Color(0xFF3DDC97);
  static const Color _skin = Color(0xFF8A5A3A);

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
    v.fill.color = const Color(0x55000010);
    canvas.drawOval(Rect.fromCenter(center: Offset(sim.px, sim.py), width: 30, height: 22), v.fill);
  }

  @override
  void build(Scene3 s, SimView v) {
    final sim = v.sim;
    if (sim.phase == Phase.ready) return;
    // Blink while safe after a hit.
    if (sim.safety > 0 && (v.time * 12).floor().isOdd) return;
    s.push();
    s.translate(sim.px, sim.py, 0);
    s.rotateZ(sim.aim);
    s.lightFixed(math.max(0.55, v.lightList.at(sim.px, sim.py)));
    s.cyl(0, 0, 0, 10, 12, 26, _body, sides: 8);
    s.ball(0, 0, 36, 10, 10, 10, _skin);
    // The torch, held out in front.
    s.box(14, 6, 22, 14, 5, 5, const Color(0xFF30344F));
    s.glow = 1;
    s.box(22, 6, 22, 2, 6, 6, warmYellow);
    s.pop();
    s.resetMaterial();
  }
}
