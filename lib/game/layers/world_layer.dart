import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

/// The compound itself: ground, walls, the small lights, and everything that
/// stands around (props and the street outside come in phase 5).
class WorldLayer extends ViewLayer {
  static const Color _outside = Color(0xFF232A4E);
  static const Color _wallTop = Color(0xFFA9855F);

  /// Where the far wall stands. The strip between it and the play area
  /// (y 0 to [b.hudHeight]) is yard the player cannot walk on: room for props.
  static const double farWallY = 0;
  static const double wallHeight = 64;

  @override
  void lights(Lights l, SimView v) {
    for (final s in b.smallLights) {
      l.point(s[0], s[1], s[2]);
    }
  }

  @override
  void backdrop(Canvas canvas, SimView v) {
    v.fill.color = _outside;
    canvas.drawRect(v.screen, v.fill);
  }

  @override
  void ground(Canvas canvas, SimView v) {
    v.fill.color = floorColor;
    canvas.drawRect(const Rect.fromLTRB(0, farWallY, b.worldWidth, b.worldHeight), v.fill);
    v.stroke
      ..color = floorLine
      ..strokeWidth = 2;
    for (var x = 60.0; x < b.worldWidth; x += 60) {
      canvas.drawLine(Offset(x, farWallY), Offset(x, b.worldHeight), v.stroke);
    }
    for (var y = 60.0; y < b.worldHeight; y += 60) {
      canvas.drawLine(Offset(0, y), Offset(b.worldWidth, y), v.stroke);
    }
    if (v.sim.phase == Phase.bright || v.sim.phase == Phase.fading) {
      v.fill.color = const Color(0x1FFFD45A);
      canvas.drawRect(const Rect.fromLTRB(0, farWallY, b.worldWidth, b.worldHeight), v.fill);
    }
  }

  @override
  void build(Scene3 s, SimView v) {
    const t = 12.0; // wall thickness
    const w = b.worldWidth, h = b.worldHeight;
    // Far wall, then the two side walls. The near wall is only a kerb, so it
    // never hides the play area.
    s.block(w / 2, farWallY - t / 2, 0, w + t * 2, t, wallHeight, wallColor, top: _wallTop);
    s.block(-t / 2, (h + farWallY) / 2, 0, t, h - farWallY, wallHeight, wallColor, top: _wallTop);
    s.block(w + t / 2, (h + farWallY) / 2, 0, t, h - farWallY, wallHeight, wallColor, top: _wallTop);
    s.block(w / 2, h + t / 2, 0, w + t * 2, t, 10, wallColor, top: _wallTop);

    // The small lights that are always on: a bulb on a short post.
    for (final l in b.smallLights) {
      s.cyl(l[0], l[1], 0, 2.5, 2, 26, const Color(0xFF596080), sides: 6);
      s.glow = 1;
      s.ball(l[0], l[1], 30, 6, 6, 6, warmYellow, sides: 6, rings: 4);
      s.disc(l[0], l[1], 30, 20, const Color(0x66FFD45A), edge: const Color(0x00FFD45A));
      s.glow = 0;
    }
  }
}
