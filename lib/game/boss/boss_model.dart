import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/scene3.dart';

/// Everything the model needs to know for one frame. The layer fills it in.
class BossPose {
  /// Where its feet are, and how far they are off the ground.
  double x = 0, y = 0, z = 0;

  /// Squash and stretch, from the feet.
  double sx = 1, sy = 1, sz = 1;

  /// Turn towards the player, lean back (face up to the camera), roll.
  double yaw = 0, lean = 0, roll = 0;

  /// How lit it is, 0 to 1, and how much of it is flashed white.
  double light = 1, white = 0;

  /// 0 is a clenched grin, 1 is wide open.
  double mouth = 0;

  /// The cable arms: raised, flung out sideways, thrust forwards (0 to 1
  /// each), and a sideways swing in world units.
  double armUp = 0, armOut = 0, armFwd = 0, sway = 0;

  /// The insulators charging up (0 to 1) and the wires crackling (0 to 1).
  double charge = 0, crackle = 0;

  /// 0 grumpy, 1 furious. Heat: 0 to 1, red-hot from inside.
  double anger = 0, heat = 0;

  /// Stages of damage showing, 0 to 4.
  int damage = 0;

  /// Where the eyes look, -1 to 1 each way, and how open they are.
  double lookX = 0, lookZ = 0, blink = 1;

  double lidLift = 0, lidTilt = 0;

  /// Walking: where in the step it is, and how strongly it steps (0 to 1).
  double step = 0, stride = 0;

  /// Arcs between the insulators, and sparks gathering round it (0 none).
  int arcs = 0;
  double gather = 0;

  /// The break-down: 0 to 1 as it swells.
  double dying = 0;

  /// Seconds, for the little movements, and a counter that changes each
  /// time the arcs should jump.
  double time = 0, arcTick = 0;

  /// The colour of the attack being wound up, and how much of it shows.
  Color tint = const Color(0xFFFFFFFF);
  double tintAmount = 0;

  Color eye = const Color(0xFFFFD45A);
}

/// The Transformer as a 3D model: a steel tank on two stubby legs, with a
/// lid, cooling fins, two ceramic insulators for horns, a wooden cross-arm
/// for shoulders and two thick cables for arms.
///
/// Built around the middle of its feet; the face looks along +y (towards the
/// camera).
class BossModel {
  static const double legH = 16, bodyW = 88, bodyD = 60, bodyH = 72;
  static const double _face = bodyD / 2 + 0.6;

  /// The model is drawn this much bigger than the sizes above.
  static const double size = 1.3;

  /// The horn tips and the lid above the ground when it stands at rest.
  static const double height = (legH + bodyH + 10 + 50) * size;
  static const double lidHeight = (legH + bodyH + 6) * size;

  static const Color _grey = Color(0xFF8795B0);
  static const Color _greyTop = Color(0xFFAEBBD2);
  static const Color _angryGrey = Color(0xFFB07478);
  static const Color _hot = Color(0xFFFF5A1E);
  static const Color _hotTop = Color(0xFFFFA23A);
  static const Color _dark = Color(0xFF2C3240);
  static const Color _socket = Color(0xFF151927);
  static const Color _fin = Color(0xFF5D6676);
  static const Color _finTop = Color(0xFF7D8799);
  static const Color _lid = Color(0xFF3B435C);
  static const Color _lidTop = Color(0xFF566182);
  static const Color _lidPanel = Color(0xFF6A7699);
  static const Color _wood = Color(0xFF7A5536);
  static const Color _woodTop = Color(0xFF9A7046);
  static const Color _boot = Color(0xFF3A4152);
  static const Color _bootTop = Color(0xFF596274);
  static const Color _ceramic = Color(0xFFEDE4CF);
  static const Color _ceramicHot = Color(0xFFFFF6A8);
  static const Color _cable = Color(0xFF2E3348);
  static const Color _cableShine = Color(0xFF596080);
  static const Color _copper = Color(0xFFD98A4A);
  static const Color _tooth = Color(0xFFE9EEF5);
  static const Color _ember = Color(0xFF8A2E14);
  static const Color _fire = Color(0xFFFFC23A);
  static const Color _plate = Color(0xFFF4DC55);
  static const Color _bolt = Color(0xFFC3CBDA);
  static const Color _dent = Color(0xFF5B6272);
  static const Color _soot = Color(0xFF22242C);
  static const Color arcColor = Color(0xFFC8F2FF);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _clear = Color(0x00FFFFFF);

  double _glow = 0;

  void build(Scene3 s, BossPose p) {
    final heat = p.heat;
    _glow = (0.14 + 0.5 * heat + 0.35 * p.dying).clamp(0.0, 0.85);
    var body = _grey, top = _greyTop;
    if (p.anger > 0) {
      final k = 0.5 * p.anger * (0.7 + 0.3 * math.sin(p.time * 9));
      body = Color.lerp(body, _angryGrey, k)!;
    }
    if (p.tintAmount > 0) {
      body = Color.lerp(body, p.tint, 0.38 * p.tintAmount)!;
      top = Color.lerp(top, p.tint, 0.3 * p.tintAmount)!;
    }
    if (heat > 0) {
      // Red-hot, with a slow throb.
      final k = (0.3 + 0.5 * heat) * (0.85 + 0.15 * math.sin(p.time * 5));
      body = Color.lerp(body, _hot, k)!;
      top = Color.lerp(top, _hotTop, k)!;
    }

    s.push();
    s.translate(p.x, p.y, p.z);
    s.rotateZ(-p.yaw);
    s.scale(p.sx * size, p.sy * size, p.sz * size);
    s.lightFixed(p.light);
    s.white = p.white;
    s.glow = _glow * 0.5;

    final lift = 7 * p.stride;
    final swing = math.sin(p.step);
    _leg(s, -1, math.max(0, swing) * lift);
    _leg(s, 1, math.max(0, -swing) * lift);

    s.translate(0, 0, legH);
    s.rotateY(p.roll);
    s.rotateX(p.lean);
    s.glow = _glow;

    // The wooden cross-arm it was bolted to, now its shoulders.
    s.block(0, -bodyD / 2 - 6, 52, 156, 9, 9, _wood, top: _woodTop);

    // The tank and the rail round its foot.
    s.block(0, 0, -2, bodyW + 8, bodyD + 8, 7, _dark);
    s.block(0, 0, 0, bodyW, bodyD, bodyH, body, top: top);

    // Cooling fins down both sides. A hard fight knocks one off.
    s.bias = -3;
    for (var i = 0; i < 4; i++) {
      final y = -21.0 + 14 * i;
      if (!(p.damage >= 4 && i == 2)) s.block(-(bodyW / 2 + 8), y, 10, 16, 4, 52, _fin, top: _finTop);
      s.block(bodyW / 2 + 8, y, 10, 16, 4, 52, _fin, top: _finTop);
    }
    s.bias = 0;

    _lidAndHorns(s, p);
    _faceOf(s, p);
    _damage(s, p);
    _arm(s, p, -1);
    _arm(s, p, 1);
    _electricity(s, p);

    s.pop();
    s.resetMaterial();
  }

  /// Only the two boots: all that is left standing after the blast.
  void buildBoots(Scene3 s, double x, double y, double light) {
    s.push();
    s.translate(x, y, 0);
    s.scale(size);
    s.lightFixed(light);
    _leg(s, -1, 0, burnt: true);
    _leg(s, 1, 0, burnt: true);
    s.pop();
    s.resetMaterial();
  }

  /// The lid by itself, for when it is blown off: lying flat around the
  /// current origin.
  void buildLid(Scene3 s) {
    s.box(0, 0, 0, bodyW + 12, bodyD + 12, 10, _lid, top: _lidTop);
    s.box(-30, 0, 7, 8, 14, 5, _dark);
    s.box(30, 0, 7, 8, 14, 5, _dark);
  }

  /// One insulator by itself, standing on the current origin.
  void buildInsulator(Scene3 s, {double charge = 0, int sheds = 3}) {
    final ceramic = charge > 0 ? Color.lerp(_ceramic, _ceramicHot, charge)! : _ceramic;
    final before = s.glow;
    s.cyl(0, 0, 0, 4, 3.4, 46, _dark, sides: 5, caps: false);
    if (charge > 0) s.glow = math.max(before, charge);
    for (var i = 0; i < sheds; i++) {
      s.cyl(0, 0, 4.0 + i * 13, 15 - 2.6 * i, 5.5 - 0.6 * i, 8.5, ceramic, sides: 8, caps: false);
    }
    s.glow = before;
  }

  void _leg(Scene3 s, double side, double lift, {bool burnt = false}) {
    s.block(side * 24, 0, lift + 5, 17, 17, legH - 5 + (burnt ? 0 : 4), burnt ? _soot : _dark);
    s.block(side * 25, 6, lift, 26, 34, 7, burnt ? _dark : _boot, top: burnt ? _boot : _bootTop);
  }

  void _lidAndHorns(Scene3 s, BossPose p) {
    if (p.lidLift > 0.5) {
      // The fire inside shows under the rattling lid.
      s.glow = 1;
      s.box(0, 0, bodyH + p.lidLift / 2, bodyW - 6, bodyD - 6, p.lidLift + 3, _fire);
      s.glow = _glow;
    }
    s.push();
    s.translate(0, 0, bodyH + p.lidLift);
    s.rotateY(p.lidTilt);
    s.rotateX(p.lidTilt * 0.6);
    s.box(0, 0, 5, bodyW + 12, bodyD + 12, 10, _lid, top: _lidTop);
    // A raised hatch in the middle and a bolt at each corner.
    s.box(0, 6, 11, 40, 30, 3, _lidPanel);
    for (var i = 0; i < 4; i++) {
      s.box(i.isEven ? -44.0 : 44.0, i < 2 ? -30.0 : 30.0, 11.5, 6, 6, 4, _bolt);
    }
    // Lifting lugs.
    s.box(0, -bodyD / 2 + 2, 13, 14, 8, 6, _dark);
    for (var side = -1.0; side <= 1; side += 2) {
      s.push();
      s.translate(side * 27, -4, 10);
      // The left one gets knocked crooked.
      final bent = side < 0 && p.damage >= 3;
      s.rotateY(side * (_hornAngle(p) + (bent ? 0.45 : 0)));
      // Tipped back, so the camera sees them from the side, not from above.
      s.rotateX(bent ? 0.05 : 0.38);
      buildInsulator(s, charge: p.charge, sheds: bent ? 2 : 3);
      // The metal cap, which lights up as the charge builds.
      final lit = math.max(p.charge, p.crackle * 0.6);
      s.glow = math.max(_glow, lit);
      s.ball(0, 0, 47, 6, 6, 6, lit > 0 ? Color.lerp(_dark, _white, lit)! : _dark, sides: 6, rings: 3);
      if (lit > 0.05) {
        s.glow = 1;
        s.white = 0;
        s.disc(0, 0, 47, 10 + 16 * lit, Color.lerp(_clear, p.tint, 0.55 * lit + 0.2)!, edge: _clear, sides: 8);
        s.white = p.white;
      }
      s.glow = _glow;
      s.pop();
    }
    s.pop();
  }

  /// How far the horns lean outwards.
  double _hornAngle(BossPose p) => 0.30 + 0.14 * p.anger + 0.3 * p.crackle + 0.25 * p.dying;

  void _front(Scene3 s, double x0, double z0, double x1, double z1, Color color) =>
      s.quad(x0, _face, z0, x0, _face, z1, x1, _face, z1, x1, _face, z0, color);

  void _faceOf(Scene3 s, BossPose p) {
    s.twoSided = true;

    // Eye sockets.
    s.bias = -40;
    _front(s, -34, 38, -6, 61, _socket);
    _front(s, 6, 38, 34, 61, _socket);

    // The mouth: a black slot full of steel teeth, with fire behind them.
    const mz = 21.0, half = 27.0, pitch = 2 * half / 5;
    final o = 2.5 + 11.5 * p.mouth;
    _front(s, -half - 2, mz - o - 2, half + 2, mz + o + 2, _socket);
    final fire = math.max(math.max(p.heat, p.charge), math.max(0.25 * p.mouth, p.dying));
    s.bias = -62;
    s.glow = math.max(_glow, 0.4 + 0.6 * fire);
    final flame = Color.lerp(_ember, _fire, fire)!;
    _front(s, -half, mz - o, half, mz + o, flame);
    // Again, split the other way, so no dark seam shows between the halves.
    s.quad(-half, _face, mz + o, half, _face, mz + o, half, _face, mz - o, -half, _face, mz - o, flame);
    s.glow = _glow;
    s.bias = -84;
    final tooth = math.min(8.5, 2 * o - 1.5);
    for (var i = 0; i < 5; i++) {
      final x = -half + i * pitch;
      s.tri(x, _face, mz + o, x + pitch, _face, mz + o, x + pitch / 2, _face, mz + o - tooth, _tooth);
      if (i < 4) {
        final lx = x + pitch / 2;
        s.tri(lx, _face, mz - o, lx + pitch, _face, mz - o, lx + pitch / 2, _face, mz - o + tooth, _tooth);
      }
    }

    // Warning stripes along the foot of the tank.
    s.bias = -40;
    for (var i = 0; i < 6; i++) {
      final x = -45.0 + i * 15;
      s.quad(x, _face + 4, -2, x + 5, _face + 4, 5, x + 12.5, _face + 4, 5, x + 7.5, _face + 4, -2, _plate);
    }

    // The danger plate.
    s.bias = -40;
    _front(s, 32, 5, 42, 18, _plate);
    s.bias = -62;
    s.tri(38.5, _face, 17, 34, _face, 11, 37.5, _face, 11, _dark);
    s.tri(36.5, _face, 12, 40, _face, 12, 35.5, _face, 6, _dark);
    s.twoSided = false;

    // Eyes that shine in the dark and follow the player.
    final wide = p.dying > 0;
    s.white = 0;
    s.glow = 1;
    for (var side = -1.0; side <= 1; side += 2) {
      final ex = side * 20.0;
      const ez = 49.5;
      var r = 9.5;
      if (wide) r += side * 2.2 * math.sin(p.time * 17) + 1.5;
      s.bias = -62;
      s.disc(ex, _face, ez, r * 1.9, Color.lerp(_clear, p.eye, 0.4)!, edge: _clear, sides: 8);
      s.bias = -84;
      s.disc(ex, _face, ez, r, p.eye, sides: 10, squash: p.blink.clamp(0.08, 1.3));
      s.bias = -100;
      final pr = wide ? 2.2 : 3.8;
      s.disc(ex + p.lookX * 4, _face + 0.5, ez + p.lookZ * 4 * p.blink.clamp(0.0, 1.0), pr, _socket, sides: 6);
    }
    s.white = p.white;
    s.glow = _glow;

    // Heavy brows: the angrier, the steeper.
    s.bias = -112;
    final slope = wide ? -0.35 : 0.28 + 0.34 * p.anger + 0.2 * p.tintAmount;
    final raise = wide ? 5.0 : -1.5 * p.anger;
    for (var side = -1.0; side <= 1; side += 2) {
      s.push();
      s.translate(side * 20, _face + 2, 61.5 + raise);
      s.rotateY(-side * slope);
      s.box(0, 0, 0, 31, 6, 6.5, _dark);
      s.pop();
    }
    s.bias = 0;
  }

  /// Dents, cracks and soot, more of them as its health falls.
  void _damage(Scene3 s, BossPose p) {
    if (p.damage <= 0) return;
    s.twoSided = true;
    s.bias = -62;
    // A stove-in corner.
    s.quad(-44, _face, 72, -44, _face, 56, -38, _face, 61, -36, _face, 72, _dent);
    s.tri(-44, _face, 56, -40, _face, 50, -38, _face, 61, _soot);
    if (p.damage >= 2) {
      // A crack down the right-hand side.
      s.ribbon(40, _face, 70, 37, _face, 58, 2.6, _soot);
      s.ribbon(37, _face, 58, 42, _face, 47, 2.6, _soot);
      s.ribbon(42, _face, 47, 38, _face, 36, 2.6, _soot);
      s.ribbon(38, _face, 36, 41, _face, 24, 2.2, _soot);
    }
    if (p.damage >= 3) {
      // Soot round the foot of the tank.
      s.quad(-44, _face, 0, -44, _face, 22, -38, _face, 15, -30, _face, 0, _soot);
      s.tri(-30, _face, 0, -38, _face, 15, -22, _face, 6, _dent);
    }
    if (p.damage >= 4) {
      s.ribbon(-40, _face, 46, -36, _face, 36, 2.6, _soot);
      s.ribbon(-36, _face, 36, -41, _face, 26, 2.6, _soot);
      // The crack spits little arcs.
      if ((p.arcTick * 0.5).floor().isEven) {
        s.glow = 1;
        _arc(s, 40, _face + 1, 66, 39, _face + 1, 30, 4, 5.1, p.arcTick, arcColor, 2);
        s.glow = _glow;
      }
    }
    s.twoSided = false;
    s.bias = 0;
  }

  // Where the last arm's hand ended up, for the arcs.
  double _hx = 0, _hy = 0, _hz = 0;

  /// One cable arm, from the end of the cross-arm to its frayed copper hand.
  void _arm(Scene3 s, BossPose p, double side) {
    final sx = side * 74, sy = -bodyD / 2 - 6, sz = 58.0;
    final wiggle = math.sin(p.time * 1.9 + side * 1.3);
    final up = p.armUp.clamp(0.0, 1.0), out = p.armOut.clamp(0.0, 1.0), fwd = p.armFwd.clamp(0.0, 1.0);
    // The hand when it just hangs.
    var hx = side * 84 + p.sway + 3 * wiggle, hy = 14 + 3 * math.cos(p.time * 1.3 + side), hz = -4.0;
    // Mixed with the hand held high, flung wide, and thrust forwards.
    final shake = math.sin(p.time * 31 + side * 2) * 5 * math.max(p.crackle, p.dying);
    hx += up * (side * 66 + shake - hx);
    hy += up * (4 - hy);
    hz += up * (132 + shake - hz);
    hx += out * (side * 132 - hx);
    hy += out * (16 - hy);
    hz += out * (64 + 6 * wiggle - hz);
    hx += fwd * (side * 46 - hx);
    hy += fwd * (86 - hy);
    hz += fwd * (36 - hz);
    // The cable sags when it hangs and bows outwards when it is raised.
    final slack = 1 - math.max(up, math.max(out, fwd));
    final cx = (sx + hx) / 2 + side * (18 + 6 * up) + p.sway * 0.5;
    final cy = (sy + hy) / 2 + 6;
    final cz = (sz + hz) / 2 - 24 * slack + 14 * up;

    s.bias = -20;
    s.ball(sx, sy, sz + 9, 6.5, 6.5, 6.5, _ceramic, sides: 6, rings: 3);
    var px = sx, py = sy, pz = sz + 6;
    for (var i = 1; i <= 4; i++) {
      final t = i / 4, u = 1 - t;
      final x = u * u * sx + 2 * u * t * cx + t * t * hx;
      final y = u * u * sy + 2 * u * t * cy + t * t * hy;
      final z = u * u * (sz + 6) + 2 * u * t * cz + t * t * hz;
      s.ribbon(px, py, pz, x, y, z, 15 - i * 0.8, _cable);
      s.ribbon(px, py, pz + 1, x, y, z + 1, 4.5, _cableShine);
      px = x;
      py = y;
      pz = z;
    }
    // The hand: a copper lug with three frayed strands for fingers.
    var dx = hx - cx, dy = hy - cy, dz = hz - cz;
    final len = math.max(1.0, math.sqrt(dx * dx + dy * dy + dz * dz));
    dx /= len;
    dy /= len;
    dz /= len;
    s.ball(hx, hy, hz, 9, 9, 9, _copper, sides: 6, rings: 3);
    final spread = 5 + 3 * math.max(up, out);
    for (var i = -1; i <= 1; i++) {
      s.ribbon(hx, hy, hz, hx + dx * 18 + i * spread * dz, hy + dy * 18, hz + dz * 18 - i * spread * dx, 4, _copper);
    }
    final live = math.max(p.crackle, p.dying);
    if (live > 0.05) {
      s.glow = 1;
      s.white = 0;
      s.disc(hx + dx * 12, hy + dy * 12, hz + dz * 12, 8 + 12 * live, Color.lerp(_clear, p.tint, 0.7)!,
          edge: _clear, sides: 8);
      if (live > 0.25) _arc(s, sx, sy, sz + 9, hx, hy, hz, 9, side * 3.3, p.arcTick, Color.lerp(p.tint, _white, 0.6)!, 3);
      s.white = p.white;
      s.glow = _glow;
    }
    s.bias = 0;
    _hx = hx;
    _hy = hy;
    _hz = hz;
  }

  /// Arcs between the insulators, sparks gathering, the storm as it dies.
  void _electricity(Scene3 s, BossPose p) {
    s.glow = 1;
    s.white = 0;
    s.bias = -130;
    final a = _hornAngle(p);
    final tx = 27 + math.sin(a) * 47, tz = bodyH + p.lidLift + 10 + math.cos(a) * 43;
    for (var i = 0; i < p.arcs; i++) {
      // The first runs tip to tip; the rest bow higher and wilder.
      _arc(s, -tx, -20, tz, tx, -20, tz + (i == 0 ? 0 : 4.0 * i), 7 + 4.0 * i, i * 1.7, p.arcTick,
          i.isEven ? arcColor : _white, i == 0 ? 3.4 : 2.6);
    }
    if (p.gather > 0) {
      // Sparks circling in, about to fly.
      final r = 118 - 58 * p.gather;
      for (var i = 0; i < 8; i++) {
        final ang = i * math.pi / 4 + p.time * (3 + 5 * p.gather);
        final x = math.cos(ang) * r, y = math.sin(ang) * r * 0.8, z = 44 + 22 * math.sin(ang * 2 + p.time * 3);
        s.disc(x, y, z, 9 + 7 * p.gather, _fire, edge: const Color(0x00FF8A3D), sides: 6);
        s.disc(x, y, z, 3 + 2 * p.gather, _ceramicHot, sides: 5);
      }
    }
    if (p.dying > 0) {
      // Arcs out of every seam, and one from hand to hand.
      for (var i = 0; i < 5; i++) {
        final ang = i * 2 * math.pi / 5 + (p.arcTick * 0.37).floor() * 1.3;
        final r = 60 + 70 * p.dying;
        _arc(s, 0, 20, 40, math.cos(ang) * r, 24 + math.sin(ang) * 20, 46 + math.sin(ang) * r * 0.9, 13, i * 2.3,
            p.arcTick, i.isEven ? arcColor : _white, 3);
      }
      _arc(s, -_hx, _hy, _hz, _hx, _hy, _hz, 14, 9.1, p.arcTick, arcColor, 3);
    }
    s.bias = 0;
    s.white = p.white;
    s.glow = _glow;
  }

  /// A jagged bolt between two points. Its shape depends only on [tick] and
  /// [seed], so it holds still between jumps.
  void _arc(Scene3 s, double ax, double ay, double az, double bx, double by, double bz, double jitter, double seed,
      double tick, Color color, double width) {
    const parts = 5;
    var px = ax, py = ay, pz = az;
    for (var i = 1; i <= parts; i++) {
      final t = i / parts;
      var x = ax + (bx - ax) * t, y = ay + (by - ay) * t, z = az + (bz - az) * t;
      if (i < parts) {
        final h = tick.floorToDouble() * 7.31 + seed * 13.7 + i * 12.9898;
        x += math.sin(h) * jitter;
        y += math.sin(h * 2.3 + 1) * jitter * 0.4;
        z += math.sin(h * 1.7 + 2) * jitter;
      }
      s.ribbon(px, py, pz, x, y, z, width, color);
      px = x;
      py = y;
      pz = z;
    }
  }
}
