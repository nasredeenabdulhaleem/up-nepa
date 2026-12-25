import 'dart:ui';

import '../../rules/sim.dart';
import '../sim_view.dart';
import 'view_layer.dart';

/// Draws every enemy except the boss, and their eyes in the dark.
class EnemyLayer extends ViewLayer {
  @override
  void under(Canvas canvas, SimView v) {
    for (final e in v.sim.enemies) {
      if (!e.active || e.kind == EnemyKind.boss) continue;
      v.fill.color = e.flash > 0 ? const Color(0xFFFFFFFF) : shadeColor;
      canvas.drawCircle(Offset(e.x, e.y), e.radius, v.fill);
      v.stroke
        ..color = shadeEdge
        ..strokeWidth = 3;
      canvas.drawCircle(Offset(e.x, e.y), e.radius, v.stroke);
    }
  }

  @override
  void over(Canvas canvas, SimView v) {
    if (v.sim.phase == Phase.bright) return;
    v.fill.color = const Color(0xB3FFF6C8);
    for (final e in v.sim.enemies) {
      if (!e.active || e.kind == EnemyKind.boss) continue;
      canvas.drawCircle(Offset(e.x - 5.5, e.y - 2), 2.4, v.fill);
      canvas.drawCircle(Offset(e.x + 5.5, e.y - 2), 2.4, v.fill);
    }
  }
}
