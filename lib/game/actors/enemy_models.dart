/// The ordinary enemies as low-poly models: Shade, small Shade, Mosquito,
/// Creeper, Big Shade and Wire Snake.
library;

import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/scene3.dart';
import '../../rules/enemy_rules.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import 'actor_math.dart';
import 'enemy_vis.dart';

const Color _white = Color(0xFFFFFFFF);
const Color _eyes = Color(0xFFFFF6C8);
const Color _pupil = Color(0xFF120A26);
const Color _mouth = Color(0xFF0A0618);
const Color _sparkYellow = Color(0xFFFFE96B);
const Color _sparkGlow = Color(0x77FFE96B);
const Color _sparkClear = Color(0x00FFE96B);

const Color _shadeBody = Color(0xFF6240D8);
const Color _shadeTrim = Color(0xFFC2A2FF);
const Color _bigBody = Color(0xFF5232BC);
const Color _bigLump = Color(0xFF8A66F0);

const Color _mosquitoBody = Color(0xFF2E7A52);
const Color _mosquitoWing = Color(0xFFBFEFD0);
const Color _mosquitoEye = Color(0xFFFF9A7A);

const Color _creeperStone = Color(0xFF9AA3C7);
const Color _creeperStoneLeg = Color(0xFF79829F);
const Color _creeperStoneSpike = Color(0xFFE8ECFF);
const Color _creeperDark = Color(0xFF6A1838);
const Color _creeperLeg = Color(0xFF8A2444);
const Color _creeperSpike = Color(0xFFD03A60);
const Color _creeperTell = Color(0xFFFF9A3D);
const Color _creeperTellGlow = Color(0x88FF9A3D);
const Color _creeperTellClear = Color(0x00FF9A3D);
const Color _creeperRush = Color(0xFFFF3D5A);
const Color _creeperRushGlow = Color(0x77FF3D5A);
const Color _creeperRushClear = Color(0x00FF3D5A);

const Color _snakeBody = Color(0xFFE08A2E);
const Color _snakeDark = Color(0xFF4A2A10);
const Color _snakePlug = Color(0xFF3C3550);
const Color _snakeMetal = Color(0xFFE8ECFF);

/// The bright edge round a Shade caught in the torch beam.
const Color _rim = Color(0xFFF6EDFF);

/// Draws one enemy from its [EnemyVis]. Holds no state of its own apart from
/// the clock, so it can also draw ghosts (copies of enemies that just left).
class EnemyModels {
  /// The least light a model gets, and how much it is whitened when unlit,
  /// so that in the dark it is a faint shape and not nothing at all.
  static const double _minLight = 0.1;
  static const double _silhouette = 0.065;

  /// Seconds, for animation.
  double time = 0;

  /// The player asked for less flashing.
  bool calm = false;

  // The whitening for this enemy (hit flash or silhouette).
  double _whiteNow = 0;

  // How lit this enemy is, 0 to 1.
  double _light = 1;

  /// Where the torch is. An enemy in its beam is lit from that side.
  double torchX = 0, torchY = 0;

  // The size the current pose is drawn at. Spots and strips that face the
  // camera do not grow with the pose by themselves: they use this.
  double _k = 1;

  void draw(Scene3 s, EnemyVis v) {
    // What the rules count as caught in the beam (its edge is enough) looks
    // caught, even when the middle of the enemy is still outside the cone.
    _light = math.max(s.lights.at(v.x, v.y), 0.85 * v.suffer);
    final dark = s.lights.dark;
    final hidden = dark * (1 - _light);
    _whiteNow = v.flash > 0 ? (calm ? 0.6 : 1.0) : _silhouette * hidden;
    s
      ..resetMaterial()
      ..lightFixed(math.max(_minLight, _light))
      ..white = _whiteNow
      ..alpha = v.alpha;
    if (dark > 0 && v.suffer > 0.02) {
      // Caught in the beam: the side towards the torch blazes, the far side
      // falls into shadow, and the whole shape shows.
      final dx = torchX - v.x, dy = torchY - v.y;
      final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
      s
        ..spotX = dx / d * 0.8
        ..spotY = dy / d * 0.8
        ..spotZ = 0.6
        ..spot = 0.62 * v.suffer * dark;
    }
    switch (v.kind) {
      case EnemyKind.boss:
        break;
      case EnemyKind.shade:
        _shade(s, v, false);
      case EnemyKind.smallShade:
        _shade(s, v, true);
      case EnemyKind.bigShade:
        _bigShade(s, v);
      case EnemyKind.mosquito:
        _mosquito(s, v);
      case EnemyKind.creeper:
        _creeper(s, v);
      case EnemyKind.wireSnake:
        _snake(s, v);
    }
    s.resetMaterial();
  }

  // ── Shared pieces ─────────────────────────────────────────────────────────

  /// Put the scene at the enemy's feet, turned its way, leaning into its
  /// run, wobbling if dazed, cowering if the beam is on it, and squashed or
  /// stretched by its spring. Needs a matching `s.pop()`.
  void _pose(Scene3 s, EnemyVis v, double size, double leanPerSpeed, {double shiver = 0, bool cower = true}) {
    s.push();
    s.translate(v.x + shiver, v.y + v.offY, v.lift);
    final speed = v.speed;
    if (speed > 8 && leanPerSpeed > 0) {
      final dir = math.atan2(v.vy, v.vx);
      s
        ..rotateZ(dir)
        ..rotateY(math.min(0.45, speed * leanPerSpeed))
        ..rotateZ(-dir);
    }
    if (v.stagger > 0) {
      final w = math.min(1.0, v.stagger * 4) * 0.26;
      s
        ..rotateX(math.sin(time * 9 + v.seed) * w)
        ..rotateY(math.cos(time * 9 + v.seed) * w);
    }
    s.rotateZ(v.face);
    final suffer = cower ? v.suffer : 0.0;
    if (suffer > 0.01) {
      // Shrinks back from the light, trembling.
      s
        ..translate(math.sin(time * 41 + v.seed) * 0.7 * suffer, 0, 0)
        ..rotateY(-0.3 * suffer);
    }
    final g = v.grow * size * actorScale * (1 - 0.1 * suffer);
    _k = g;
    s.scale(g * (1 - 0.22 * v.squash), g * (1 - 0.22 * v.squash), g * (1 + 0.42 * v.squash));
  }

  /// A bright edge all round a body of radius [r] whose middle is at height
  /// [z] in the current pose, while the torch beam is on it.
  void _rimLight(Scene3 s, EnemyVis v, double z, double r) {
    if (v.suffer <= 0.05 || s.lights.dark <= 0) return;
    s
      ..glow = 1
      ..white = 0
      ..alpha = v.alpha * v.suffer * (calm ? 0.7 : 0.9)
      // Behind the body, so that only its edge shows.
      ..bias = r * _k * 1.6;
    s.disc(0, 0, z, r * _k * 1.17, _rim, sides: 10);
    s
      ..glow = 0
      ..white = _whiteNow
      ..alpha = v.alpha
      ..bias = 0;
  }

  /// A pair of glowing eyes at (x, ±y, z) in the current pose. They blink,
  /// squint in the beam, droop when dazed and go wide in a panic.
  void _eyePair(Scene3 s, EnemyVis v, double x, double y, double z, double r, Color color, {double open = 1}) {
    var lid = open;
    if (v.suffer > 0.3) lid = math.min(lid, 0.42);
    if (v.stagger > 0) lid = math.min(lid, 0.5);
    if (v.blink > 0) lid = 0.12;
    final size = (v.flee > 0 ? r * 1.3 : r) * actorScale;
    s
      ..glow = 1
      ..bias = -v.radius * 0.6;
    s.disc(x, y, z, size, color, sides: 5, squash: lid);
    s.disc(x, -y, z, size, color, sides: 5, squash: lid);
    s
      ..glow = 0
      ..bias = 0;
  }

  /// Little stars circling over a dazed head.
  void _stars(Scene3 s, EnemyVis v, double z) {
    if (v.stagger <= 0) return;
    s.glow = 1;
    for (var k = 0; k < 3; k++) {
      final a = time * 7 + k * 2.094 + v.seed;
      s.disc(
        v.x + math.cos(a) * v.radius * 0.9,
        v.y + v.offY + math.sin(a) * v.radius * 0.9,
        v.lift + z * actorScale + 2 * math.sin(a * 2),
        3.4,
        _sparkYellow,
        sides: 4,
      );
    }
    s.glow = 0;
  }

  // ── Shade and small Shade ─────────────────────────────────────────────────

  /// A little hooded ghost with horns: it bobs along like a jellyfish, a
  /// wisp of tail trailing behind, stubby arms reaching for the player.
  void _shade(Scene3 s, EnemyVis v, bool small) {
    final panic = v.flee > 0;
    final t = time * (panic ? 15 : 5.5) + v.seed;
    final pulse = math.sin(t);
    final hover = 3 + 2.2 * pulse;
    _pose(s, v, v.radius / 14.5, 0.0042);
    s.scale(1 - 0.06 * pulse, 1 - 0.06 * pulse, 1 + 0.1 * pulse);
    _rimLight(s, v, hover + 14, 14.8);
    s.ball(0, 0, hover + 14, 14.5, 14.5, 15, _shadeBody, sides: 8, rings: 4);

    // The wisp, wagging.
    s
      ..push()
      ..translate(-9, 0, hover + 7)
      ..rotateZ(math.sin(t * 0.5) * 0.5)
      ..rotateY(-2.15);
    s.cyl(0, 0, 0, 7, 0, 14, _shadeBody, sides: 4, caps: false);
    s.pop();

    // Horns.
    for (var side = -1; side <= 1; side += 2) {
      s
        ..push()
        ..translate(1, side * 7.5, hover + 25)
        ..rotateX(-0.5 * side)
        ..rotateY(-0.3);
      s.cyl(0, 0, 0, 3.6, 0, 10, _shadeTrim, sides: 4, caps: false);
      s.pop();
    }

    if (!small) {
      // Arms: reaching forward, thrown up in a panic or when the beam bites.
      final up = panic || v.suffer > 0.5 ? 9.0 : 0.0;
      final reach = 7 + 2 * math.sin(t + 1);
      s.ball(reach - up * 0.5, 13.5, hover + 11 + up, 4.5, 3.4, 3.4, _shadeTrim, sides: 4, rings: 2);
      s.ball(reach - up * 0.5, -13.5, hover + 11 + up - 1.5 * pulse, 4.5, 3.4, 3.4, _shadeTrim, sides: 4, rings: 2);
    }
    _eyePair(s, v, 11.6, 6, hover + 18, small ? 3.9 : 3.4, _eyes);
    if (_light > 0.3 && !small) {
      // A mouth, wide open when the light hurts.
      s.bias = -6;
      s.disc(13.6, 0, hover + 9.5, (v.suffer > 0.3 ? 3.6 : 2.2) * _k, _mouth, sides: 5, squash: 0.7);
      s.bias = 0;
    }
    s.pop();
    _stars(s, v, v.radius * 2.1);
  }

  // ── Big Shade ─────────────────────────────────────────────────────────────

  /// A great wobbling jelly with smaller ones bulging under its skin, which
  /// is what it bursts into.
  void _bigShade(Scene3 s, EnemyVis v) {
    final t = time * (v.flee > 0 ? 9 : 3) + v.seed;
    final wob = math.sin(t);
    _pose(s, v, v.radius / 28, 0.004);
    s
      ..rotateX(0.07 * math.sin(t * 0.7))
      ..scale(1 + 0.07 * wob, 1 - 0.05 * wob, 1 - 0.08 * wob);
    _rimLight(s, v, 24, 27);
    s.ball(0, 0, 24, 27, 27, 25, _bigBody, sides: 8, rings: 4);

    // The little ones inside, pushing to get out.
    final a = 8.5 + 1.6 * math.sin(t * 1.7), c = 8.5 + 1.6 * math.sin(t * 1.3 + 2), d = 8 + 1.6 * math.sin(t * 2.1 + 4);
    s.ball(-9, 15, 39, a, a, a, _bigLump, sides: 4, rings: 3);
    s.ball(-13, -12, 36, c, c, c, _bigLump, sides: 4, rings: 3);
    s.ball(3, -2, 47, d, d, d, _bigLump, sides: 4, rings: 3);

    for (var side = -1; side <= 1; side += 2) {
      s
        ..push()
        ..translate(9, side * 15, 43)
        ..rotateX(-0.55 * side)
        ..rotateY(-0.2);
      s.cyl(0, 0, 0, 5, 0, 14, _shadeTrim, sides: 4, caps: false);
      s.pop();
      // Stubby arms that flap as it wobbles.
      s.ball(9, side * 27, 19 + 3 * wob * side, 7, 5, 5, _shadeTrim, sides: 4, rings: 2);
    }
    _eyePair(s, v, 22.5, 9.5, 31, 5.6, _eyes);
    s.bias = -v.radius * 0.7;
    if (v.blink <= 0) {
      s.disc(23.8, 9.5, 31, 2.3 * actorScale, _pupil, sides: 4);
      s.disc(23.8, -9.5, 31, 2.3 * actorScale, _pupil, sides: 4);
    }
    s.disc(26, 0, 17, (v.suffer > 0.3 ? 8 : 6.5) * _k, _mouth, sides: 6, squash: v.suffer > 0.3 ? 0.8 : 0.45);
    s.bias = 0;
    s.pop();
    _stars(s, v, v.radius * 2.05);
  }

  // ── Mosquito ──────────────────────────────────────────────────────────────

  /// A speck with fast wings that never flies straight.
  void _mosquito(Scene3 s, EnemyVis v) {
    final t = time + v.seed;
    final dazed = v.stagger > 0;
    final z = dazed ? 9.0 : 21 + 4 * math.sin(t * 11) + 2 * math.sin(t * 37);
    s
      ..push()
      ..translate(v.x + 1.5 * math.sin(t * 29), v.y + v.offY + 1.5 * math.cos(t * 23), v.lift + z)
      // A dazed one spins.
      ..rotateZ(dazed ? time * 14 + v.seed : v.face)
      ..rotateY(0.25)
      ..scale(v.grow * v.radius / 7 * actorScale * (1 + 0.3 * v.squash));
    s.ball(0, 0, 0, 6.5, 2.8, 2.8, _mosquitoBody, sides: 4, rings: 2);
    s.ribbon(5.5, 0, -0.5, 11.5, 0, -2.5, 1.1, _mosquitoBody);
    s.ribbon(-1, 1, -2, -3.5, 3.5, -7, 0.9, _mosquitoBody);
    s.ribbon(-1, -1, -2, -3.5, -3.5, -7, 0.9, _mosquitoBody);
    // Wings: they catch a little light even in the dark.
    final flap = math.sin(time * 45 + v.seed) * 0.9;
    final wy = 1 + 9.5 * math.cos(flap), wz = 2 + 9.5 * math.sin(flap);
    s
      ..twoSided = true
      ..glow = 0.42
      ..alpha = v.alpha * 0.8;
    s.tri(1.5, 1, 2, -3, 1, 2, -1.5, wy, wz, _mosquitoWing);
    s.tri(1.5, -1, 2, -3, -1, 2, -1.5, -wy, wz, _mosquitoWing);
    s
      ..twoSided = false
      ..alpha = v.alpha
      ..glow = 1
      ..bias = -4;
    // Two hot pink points: in the dark they are all there is to see of it.
    s.disc(5, 2.1, 1.3, 2.5, _mosquitoEye, sides: 4);
    s.disc(5, -2.1, 1.3, 2.5, _mosquitoEye, sides: 4);
    s
      ..glow = 0
      ..bias = 0;
    s.pop();
  }

  // ── Creeper ───────────────────────────────────────────────────────────────

  /// A low six-legged crawler with a spiked back. Light turns it to stone
  /// (eyes shut, legs tucked). Out of the light it wakes: it shivers and
  /// rears back with orange eyes, then scuttles flat out with red ones.
  void _creeper(Scene3 s, EnemyVis v) {
    final panic = v.flee > 0;
    final frozen = !panic && v.state == EnemyRules.creeperFrozen;
    final tell = !panic && v.state == EnemyRules.creeperTell;
    final rush = !frozen && !tell;
    final body = frozen ? _creeperStone : _creeperDark;
    final leg = frozen ? _creeperStoneLeg : _creeperLeg;
    final spike = frozen ? _creeperStoneSpike : _creeperSpike;
    final moving = (v.speed / 60).clamp(0.0, 1.0);

    // It shivers just before it runs.
    final shiver = tell ? math.sin(time * (calm ? 24 : 70)) * (calm ? 1.2 : 2.5) : 0.0;
    _pose(s, v, v.radius / 13, 0, shiver: shiver, cower: false);
    if (tell) {
      // Winding up: it pulls back and lifts its front.
      final wind = 1 - (v.timer / b.creeperTellTime).clamp(0.0, 1.0);
      s
        ..translate(-5 * wind, 0, 0)
        ..rotateY(-0.32 * wind);
    }
    if (rush && moving > 0.5) s.scale(1.22, 0.9, 0.92);
    final step = v.gait * 0.36;
    final bob = rush ? 1.2 * math.sin(step * 2) * moving : 0.0;
    final low = frozen ? -1.5 : bob;

    s.ball(0, 0, 7 + low, 13, 10.5, 6.5, body, sides: 7, rings: 3);
    s.cyl(-6.5, 0, 11 + low, 2.6, 0, 5, spike, sides: 4, caps: false);
    s.cyl(0, 0, 12 + low, 3, 0, 7.5, spike, sides: 4, caps: false);
    s.cyl(6.5, 0, 11 + low, 2.6, 0, 5, spike, sides: 4, caps: false);

    // Six legs, three and three in turn.
    final spread = frozen ? 12.5 : 20.0, knee = frozen ? 7.0 : 11.5;
    for (var side = -1; side <= 1; side += 2) {
      for (var i = 0; i < 3; i++) {
        final phase = step + (i + (side > 0 ? 0 : 1)) * math.pi;
        final stride = math.sin(phase) * 5 * moving;
        final up = math.max(0.0, math.cos(phase)) * 3.5 * moving;
        final lx = -7.5 + i * 7.5;
        s.ribbon(lx, side * 8, 6 + low, lx * 1.25, side * (spread - 5), knee, 2.8, leg);
        s.ribbon(lx * 1.25, side * (spread - 5), knee, lx * 1.4 + stride, side * spread, up, 2.2, leg);
      }
    }

    if (frozen) {
      // Shut eyes: it is a statue for now.
      s.bias = -6;
      s.ribbon(10, 2, 10.5 + low, 10, 7, 9.8 + low, 1.5, _creeperDark);
      s.ribbon(10, -2, 10.5 + low, 10, -7, 9.8 + low, 1.5, _creeperDark);
      s.bias = 0;
    } else {
      // Orange and flickering while it winds up, red when it comes.
      final flicker = tell && !calm && math.sin(time * 40) > 0;
      final eye = tell && !flicker ? _creeperTell : _creeperRush;
      // A glow round the eyes that swells as it winds up and burns red as
      // it comes: the warning must carry across a dark yard.
      final wind = tell ? 1 - (v.timer / b.creeperTellTime).clamp(0.0, 1.0) : 1.0;
      s
        ..glow = 1
        ..bias = -4;
      s.disc(
        9.5,
        0,
        11 + low,
        rush ? 11.5 : 7 + 7 * wind,
        rush ? _creeperRushGlow : _creeperTellGlow,
        edge: rush ? _creeperRushClear : _creeperTellClear,
        sides: 6,
      );
      _eyePair(s, v, 9.5, 4.6, 11 + low, rush ? 3.2 : 2.9 + 1.1 * wind, eye);
    }
    s.pop();

    if (rush && v.speed > 70) {
      // Speed lines behind it.
      final dx = -v.vx / v.speed, dy = -v.vy / v.speed;
      s
        ..glow = 0.85
        ..alpha = v.alpha * 0.8;
      for (var i = -1; i <= 1; i++) {
        final ox = v.x - dy * i * 7, oy = v.y + v.offY + dx * i * 7;
        final z = v.lift + 6 + (i == 0 ? 5 : 0);
        s.ribbon(
          ox + dx * 15,
          oy + dy * 15,
          z,
          ox + dx * 34,
          oy + dy * 34,
          z,
          2.4,
          _creeperRush,
          end: _creeperRushClear,
        );
      }
      s
        ..glow = 0
        ..alpha = v.alpha;
    }
    _stars(s, v, v.radius * 1.6);
  }

  // ── Wire Snake ────────────────────────────────────────────────────────────

  /// A live cable in orange and black bands whose head is a plug: two metal
  /// prongs for fangs and a spark between them. It slithers up, rears and
  /// spits sparks as a warning, shoots along its line, then lies limp.
  void _snake(Scene3 s, EnemyVis v) {
    final panic = v.flee > 0;
    final state = panic ? EnemyRules.snakeApproach : v.state;
    final warn = state == EnemyRules.snakeWarn;
    final dash = state == EnemyRules.snakeDash;
    final rest = state == EnemyRules.snakeRest;
    final slither = !warn && !dash && !rest;
    final wiggle = dash ? 0.5 : (warn ? 2.0 : (rest ? 1.5 : (panic ? 6.0 : 5.0)));
    final rate = panic ? 22.0 : (rest ? 3.0 : 9.0);
    final rear = warn ? math.min(1.0, v.stateAge * 5) : 0.0;
    final grow = warn ? 1 - (v.timer / b.snakeWarnTime).clamp(0.0, 1.0) : 0.0;
    final size = v.grow * v.radius / 12 * actorScale;
    _k = size;
    final offY = v.offY;
    final wave = time * rate + v.seed;

    // The part of its height that is not the wall under each joint.
    final climbHead = v.climbing ? wallLift(v.x, v.y) : 0.0;
    final carried = v.lift - climbHead;
    final headZ = v.lift + (4 + 9 * rear + (slither ? 1.5 * math.sin(wave) : 0)) * size;
    final t = v.trail;
    var px = v.x, py = v.y + offY, pz = headZ;
    for (var i = 1; i < EnemyTracker.joints; i++) {
      final ax = t[i * 2 - 2] - t[i * 2], ay = t[i * 2 - 1] - t[i * 2 + 1];
      final al = math.max(1e-3, math.sqrt(ax * ax + ay * ay));
      final side = math.sin(wave - i * 1.3) * wiggle * math.min(1.0, i / 2);
      final jx = t[i * 2] - ay / al * side, jy = t[i * 2 + 1] + ax / al * side + offY;
      var jz =
          (3 + (slither ? 2.2 * (1 + math.sin(wave - i * 1.3 + 1.2)) : 0) + rear * math.max(0, 3 - i) * 2.5) * size;
      jz += carried + (v.climbing ? wallLift(jx, jy) : 0);
      final dx = px - jx, dy = py - jy, dz = pz - jz;
      final flat = math.max(1e-3, math.sqrt(dx * dx + dy * dy));
      final w = (6.6 - i * 0.35) * size;
      s
        ..push()
        ..translate((px + jx) / 2, (py + jy) / 2, (pz + jz) / 2)
        ..rotateZ(math.atan2(dy, dx))
        ..rotateY(-math.atan2(dz, flat));
      // The ends of a length of cable are hidden inside its neighbours.
      final long = math.sqrt(flat * flat + dz * dz) + 1.5;
      s.box(0, 0, 0, long, w, w * 0.85, i.isOdd ? _snakeBody : _snakeDark, ends: false);
      s.pop();
      if (i == EnemyTracker.joints - 1) {
        // The frayed end of the cable.
        s.ribbon(
          jx,
          jy,
          jz,
          jx - dx / flat * 6 - dy / flat * 3,
          jy - dy / flat * 6 + dx / flat * 3,
          jz + 2,
          1.2,
          _sparkYellow,
        );
        s.ribbon(
          jx,
          jy,
          jz,
          jx - dx / flat * 6 + dy / flat * 3,
          jy - dy / flat * 6 - dx / flat * 3,
          jz + 1,
          1.2,
          _sparkYellow,
        );
      }
      px = jx;
      py = jy;
      pz = jz;
    }

    // The head: a plug.
    final shake = warn && !calm ? math.sin(time * 60) * 1.2 * grow : 0.0;
    s
      ..push()
      ..translate(v.x + shake, v.y + offY, headZ)
      ..rotateZ(v.face)
      ..rotateY(-0.5 * rear + (rest ? 0.12 : 0))
      ..scale(size * (1 - 0.2 * v.squash), size * (1 - 0.2 * v.squash), size * (1 + 0.4 * v.squash));
    if (dash) s.white = math.max(_whiteNow, 0.55);
    s.box(1, 0, 0, 13, 10.5, 8, _snakePlug);
    s.box(-6.5, 0, 0, 3, 8, 6.5, _snakeBody);
    s.glow = 0.35;
    s.ribbon(7, 2.7, 0, 14, 2.7, 0, 2.6 * size, _snakeMetal);
    s.ribbon(7, -2.7, 0, 14, -2.7, 0, 2.6 * size, _snakeMetal);
    s
      ..glow = 0
      ..white = _whiteNow;
    if (!dash) _eyePair(s, v, 2.5, 3.3, 4.9, 2.5, _eyes, open: rest ? 0.4 : 1);
    // The spark between the prongs.
    final tick = (time * (calm ? 8 : 24)).floor();
    final fizz = math.sin(tick * 12.9898 + v.seed) * 43758.5453;
    final chance = fizz - fizz.floorToDouble();
    final spark = dash ? 5.5 : (warn ? 3 + 3 * grow : (rest ? 0.0 : (chance > 0.55 ? 1.2 + 2 * chance : 0.0)));
    if (spark > 0) {
      s
        ..glow = 1
        ..bias = -6;
      s.disc(14.5, 0, 0, spark * 2.2 * actorScale, _sparkGlow, edge: _sparkClear, sides: 5);
      s.disc(14.5, 0, 0, spark * actorScale, calm || tick.isEven ? _sparkYellow : _white, sides: 4);
      s
        ..glow = 0
        ..bias = 0;
    }
    s.pop();

    if (warn) {
      // Bright sparks jump off its head, more wildly as the dash gets near.
      s.glow = 1;
      final hx = v.x, hy = v.y + offY;
      for (var i = 0; i < 4; i++) {
        final a = tick * 2.4 + i * 1.571 + math.sin(tick * 1.7 + i) * 0.6;
        final el = 0.35 + 0.45 * math.sin(tick * 0.9 + i * 2.1);
        final near = v.radius * 0.6, far = v.radius + 8 + 14 * grow + 6 * math.sin(tick * 3.1 + i * 2);
        final cx = math.cos(a) * math.cos(el), cy = math.sin(a) * math.cos(el), cz = math.sin(el);
        s.ribbon(
          hx + cx * near,
          hy + cy * near,
          headZ + cz * near,
          hx + cx * far,
          hy + cy * far,
          headZ + cz * far,
          2.6,
          calm || (tick + i).isOdd ? _sparkYellow : _white,
        );
      }
      s.disc(hx, hy, headZ, 20 + 13 * grow, _sparkGlow, edge: _sparkClear, sides: 6);
      s.glow = 0;
    } else if (dash) {
      // A live wire: a bright streak, so the dash shows in the dark.
      final cx = math.cos(v.angle), cy = math.sin(v.angle);
      s.glow = 1;
      s.ribbon(v.x, v.y + offY, headZ, v.x - cx * 54, v.y + offY - cy * 54, headZ, 5.5, _sparkYellow, end: _sparkClear);
      s.glow = 0;
    }
    _stars(s, v, v.radius * 1.7);
  }
}
