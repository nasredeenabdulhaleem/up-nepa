import 'dart:ui';

import '../../render3d/scene3.dart';

/// Small helpers for building models out of flat faces. The scene draws only
/// the side of a face that its corners are listed for; these take care of
/// the order.

/// A face looking towards the camera (towards +y).
void faceS(Scene3 s, double x0, double x1, double y, double z0, double z1, Color c) =>
    s.quad(x0, y, z0, x0, y, z1, x1, y, z1, x1, y, z0, c);

/// A face looking right (towards +x).
void faceE(Scene3 s, double x, double y0, double y1, double z0, double z1, Color c) =>
    s.quad(x, y0, z0, x, y1, z0, x, y1, z1, x, y0, z1, c);

/// A face looking left (towards -x).
void faceW(Scene3 s, double x, double y0, double y1, double z0, double z1, Color c) =>
    s.quad(x, y0, z0, x, y0, z1, x, y1, z1, x, y1, z0, c);

/// A face looking up.
void faceUp(Scene3 s, double x0, double x1, double y0, double y1, double z, Color c) =>
    s.quad(x0, y0, z, x1, y0, z, x1, y1, z, x0, y1, z, c);

/// The scene sorts triangles by how far their middles are. A patch painted
/// on a wall (a window, a stain) lies in the same plane, and its triangles
/// may sit lower than the wall's, which makes them count as further away and
/// vanish behind it. This is the `bias` that pulls a patch from [z0] to [z1]
/// in front of an upright wall from [wallZ0] to [wallZ1].
double decalBias(double wallZ0, double wallZ1, double z0, double z1) {
  final wallHighest = wallZ0 + (wallZ1 - wallZ0) * 2 / 3, patchLowest = z0 + (z1 - z0) / 3;
  final behind = 0.85 * (wallHighest - patchLowest);
  return (behind > 0 ? -behind : 0) - 1.5;
}

/// Light the next shapes as one object standing at (x, y), with a little
/// light of their own ([ambient]) so they never vanish completely at night.
void litAt(Scene3 s, double x, double y, [double ambient = 0.07]) {
  s.lightFrom(x, y);
  s.glow = ambient;
}

/// A bulb with a soft halo. [level] 0 is off, 1 is fully on.
void bulb(
  Scene3 s,
  double x,
  double y,
  double z,
  double radius,
  double level,
  Color on,
  Color off,
  Color halo,
  double haloRadius, {
  int sides = 6,
  double offGlow = 0.1,
}) {
  if (level > 0.02) {
    s.glow = 1;
    s.alpha = level;
    s.disc(x, y, z, haloRadius * (0.6 + 0.4 * level), halo, edge: _clear, sides: 6);
    s.alpha = 1;
  }
  if (level > 0.5) {
    s.glow = 1;
    s.bias = -3;
    s.disc(x, y, z, radius, on, sides: sides);
  } else {
    s.glow = offGlow + level;
    s.bias = -3;
    s.disc(x, y, z, radius, off, sides: sides);
  }
  s.bias = 0;
  s.glow = 0;
}

const Color _clear = Color(0x00FFD45A);
