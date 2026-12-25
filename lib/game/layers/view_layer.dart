import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../sim_view.dart';

/// One part of the drawing that lives in its own file. [SimView] calls every
/// layer at fixed points in each frame, in the order below; every method does
/// nothing unless overridden.
///
/// World coordinates are the rules' own: the play area is 540 x 960, x to the
/// right, y from the far wall towards the camera, and z is height. Screen
/// coordinates are design units: the HUD lives in a 540 x 960 box, and
/// [SimView.screen] is the part of the screen that can be seen (wider than
/// the box on a computer, taller on a long phone).
abstract class ViewLayer {
  void update(double dt, SimView v) {}

  /// Something happened in the rules (once per event).
  void event(SimEvent e, SimView v) {}

  /// 1. Add this frame's lights with [Lights.point]. The darkness on the
  /// ground and the lighting of every model both come from this list.
  void lights(Lights l, SimView v) {}

  /// 2. Screen space, behind everything.
  void backdrop(Canvas canvas, SimView v) {}

  /// 3. Flat things on the ground, drawn with ordinary canvas calls in world
  /// (x, y): floor, stains, shadows. The darkness covers them.
  void ground(Canvas canvas, SimView v) {}

  /// Older way to open a hole in the darkness; use [lights] instead.
  void cut(Canvas canvas, SimView v) {}

  /// 4. Flat things on the ground that show even in the dark, drawn in world
  /// (x, y) on top of the darkness: warnings, glowing rings.
  void groundGlow(Canvas canvas, SimView v) {}

  /// 5. Models: add shapes to the 3D scene.
  void build(Scene3 s, SimView v) {}

  /// 6. Screen space, on top of the 3D scene: light shafts, flares, flashes.
  /// Use [SimView.cam] to find where a world point is on the screen.
  void glow(Canvas canvas, SimView v) {}

  /// 7. The HUD and other fixed interface, in the 540 x 960 design box. Not
  /// affected by screen shake.
  void hud(Canvas canvas, SimView v) {}

  /// 8. Full-screen panels drawn last of all (menus, upgrade cards, the debug
  /// display).
  void overlay(Canvas canvas, SimView v) {}

  /// A tap or click at design position ([x], [y]). Return true to swallow
  /// it. Layers are asked last-drawn first.
  bool tap(SimView v, double x, double y) => false;
}
