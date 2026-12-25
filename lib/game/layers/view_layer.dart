import 'dart:ui';

import '../sim_view.dart';

/// One part of the drawing that lives in its own file. [SimView] calls every
/// layer at fixed points in each frame; every method does nothing unless
/// overridden. Coordinates are world units (the play area is 540 x 960).
abstract class ViewLayer {
  void update(double dt) {}

  /// Things on the ground, drawn before the darkness so only light shows them.
  void under(Canvas canvas, SimView v) {}

  /// Called while the darkness sheet is being cut. Use [SimView.cutLight] to
  /// open a soft hole of light.
  void cut(Canvas canvas, SimView v) {}

  /// Things drawn on top of the darkness, so they show even in the dark
  /// (eyes, glowing things).
  void over(Canvas canvas, SimView v) {}

  /// The HUD strip and other fixed interface. Not affected by screen shake.
  void hud(Canvas canvas, SimView v) {}

  /// Full-screen panels drawn last of all (upgrade cards, the debug display).
  void overlay(Canvas canvas, SimView v) {}

  /// A tap or click at world position ([x], [y]). Return true to swallow it.
  /// Layers are asked last-drawn first.
  bool tap(SimView v, double x, double y) => false;
}
