/// What the drawing remembers about each enemy from frame to frame.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../../rules/enemy_rules.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import 'actor_math.dart';

/// How an enemy left the game.
enum Gone {
  /// Destroyed by the torch (or anything else that is not the wave).
  killed,

  /// Dissolved by the wave of light.
  byLight,

  /// Ran for the fence and got over it.
  fled,

  /// Taken away without ceremony (a new run, a skipped night).
  cleared,
}

/// One enemy as the drawing sees it: a copy of what the rules say, plus the
/// animation that belongs to the drawing alone.
class EnemyVis {
  EnemyVis(int slot) : seed = slot * 2.399;

  bool active = false;
  EnemyKind kind = EnemyKind.shade;

  // Copied from the rules.
  double x = 0, y = 0, radius = 0, angle = 0, timer = 0, flash = 0, flee = 0, stagger = 0, hpShare = 1;
  int state = 0;

  /// Speed over the ground, smoothed.
  double vx = 0, vy = 0;

  /// Which way the body is turned.
  double face = math.pi / 2;

  /// Seconds since it was first seen, and since [state] last changed.
  double age = 0, stateAge = 0;

  /// True for one update after [state] changed.
  bool changed = false;

  /// True while it is still coming over (or leaving over) a side wall or the
  /// kerb: it is carried up and over by [wallLift].
  bool climbing = false;

  /// 1 falling to 0: dropping in from the top of the far wall.
  double drop = 0;

  /// Extra height (a fleeing enemy's last leap over the fence).
  double hop = 0, hopSpeed = 0;

  /// Squash and stretch: 0 at rest, positive taller, on a spring.
  double squash = 0, squashSpeed = 0;

  /// Seconds left of the current blink, and until the next one.
  double blink = 0, blinkIn = 2;

  /// 0 to 1: how much it is cowering in the torch beam.
  double suffer = 0;
  bool inBeam = false;

  /// Seconds until its next puff of smoke, dust or sweat.
  double puff = 0;

  /// The walk cycle: an angle that grows with the distance covered.
  double gait = 0;

  /// 1 is solid (a leaping ghost fades out).
  double alpha = 1;

  /// A different number for every slot, so they do not move in step.
  final double seed;

  /// A Wire Snake's joints, head first: x, y pairs.
  final Float32List trail = Float32List(EnemyTracker.joints * 2);

  double get speed => math.sqrt(vx * vx + vy * vy);

  /// The size it is drawn at as it pops into view.
  double get grow => popIn(age);

  /// Where the drawing is moved to along y while it drops in.
  double get offY => drop > 0 ? (-4 - y) * drop * drop : 0;

  /// How high off the ground it is carried right now.
  double get lift {
    var z = hop;
    if (climbing) z += wallLift(x, y);
    if (drop > 0) z += (wallTop + 2) * drop * drop + 80 * drop * (1 - drop);
    return z;
  }

  void copyFrom(EnemyVis o) {
    active = o.active;
    kind = o.kind;
    x = o.x;
    y = o.y;
    radius = o.radius;
    angle = o.angle;
    timer = o.timer;
    flash = o.flash;
    flee = o.flee;
    stagger = o.stagger;
    hpShare = o.hpShare;
    state = o.state;
    vx = o.vx;
    vy = o.vy;
    face = o.face;
    age = o.age;
    stateAge = o.stateAge;
    changed = false;
    climbing = o.climbing;
    drop = o.drop;
    hop = o.hop;
    hopSpeed = o.hopSpeed;
    squash = o.squash;
    squashSpeed = o.squashSpeed;
    blink = o.blink;
    blinkIn = o.blinkIn;
    suffer = o.suffer;
    inBeam = o.inBeam;
    puff = o.puff;
    gait = o.gait;
    alpha = o.alpha;
    trail.setAll(0, o.trail);
  }
}

/// Watches the enemy pool and keeps one [EnemyVis] for each place in it. The
/// rules' events carry no position, so this is also how the drawing notices
/// an enemy arriving, dying or getting away.
class EnemyTracker {
  /// A Wire Snake's head and the joints that follow it.
  static const int joints = 8;
  static const double jointGap = 7;

  /// A slot whose enemy moved further than this in one frame was given to a
  /// new enemy.
  static const double _jump = 100;

  static const double dropTime = 0.32;

  final List<EnemyVis> vis = List.generate(b.maxEnemies, EnemyVis.new);
  final math.Random _random = math.Random(11);

  // The night and the phase at the last update, to notice a new run or a
  // skipped night however long the frame was.
  int _night = -1;
  Phase _phase = Phase.ready;

  /// Forget every enemy without any ceremony: a new night or a new run has
  /// begun, and whatever was still here was taken away, not destroyed.
  void clear() {
    for (final v in vis) {
      v.active = false;
    }
  }

  /// Catch up with the rules. [onGone] is told about every enemy that left
  /// since the last call, while its record still holds its last moment.
  void update(GameSim sim, double dt, void Function(EnemyVis v, Gone how) onGone) {
    final restarted = (_phase == Phase.gameOver || _phase == Phase.ready) && sim.phase != _phase;
    if (sim.night != _night || restarted) clear();
    _night = sim.night;
    _phase = sim.phase;
    final enemies = sim.enemies;
    for (var i = 0; i < enemies.length && i < vis.length; i++) {
      final e = enemies[i];
      final v = vis[i];
      final here = e.active && e.kind != EnemyKind.boss;
      if (v.active) {
        final dx = e.x - v.x, dy = e.y - v.y;
        if (!here || e.kind != v.kind || dx * dx + dy * dy > _jump * _jump) {
          onGone(v, _how(sim, v));
          v.active = false;
        }
      }
      if (!here) continue;
      if (!v.active) _arrive(sim, v, e);
      _follow(sim, v, e, dt);
    }
  }

  Gone _how(GameSim sim, EnemyVis v) {
    if (sim.phase == Phase.wave || sim.phase == Phase.bright) return Gone.byLight;
    if (v.flee > 0) return Gone.fled;
    // A new run or a skipped night empties the compound at once.
    if (sim.phase == Phase.ready || (sim.phase == Phase.dark && sim.phaseTime < 0.1)) return Gone.cleared;
    return Gone.killed;
  }

  void _arrive(GameSim sim, EnemyVis v, Enemy e) {
    v
      ..active = true
      ..kind = e.kind
      ..x = e.x
      ..y = e.y
      ..vx = 0
      ..vy = 0
      ..age = 0
      ..stateAge = 0
      ..state = e.state
      ..changed = false
      ..hop = 0
      ..hopSpeed = 0
      ..squash = -0.5
      ..squashSpeed = 0
      ..blink = 0
      ..blinkIn = 0.5 + _random.nextDouble() * 3
      ..suffer = 0
      ..puff = 0
      ..gait = _random.nextDouble() * 6
      ..alpha = 1
      ..flash = 0
      ..stagger = 0
      ..flee = 0;
    final toPlayer = math.atan2(sim.py - e.y, sim.px - e.x);
    v.face = e.kind == EnemyKind.wireSnake || e.kind == EnemyKind.creeper ? toPlayer : faceCamera(toPlayer);
    // Over the far wall it drops in; over the others it climbs.
    final top = e.y < b.hudHeight;
    v.drop = top ? 1 : 0;
    v.climbing = !top && (e.x < 0 || e.x > b.worldWidth || e.y > b.worldHeight);
    final back = e.kind == EnemyKind.wireSnake ? e.angle + math.pi : 0.0;
    for (var j = 0; j < joints; j++) {
      v.trail[j * 2] = e.x + math.cos(back) * j * jointGap;
      v.trail[j * 2 + 1] = e.y + math.sin(back) * j * jointGap;
    }
  }

  void _follow(GameSim sim, EnemyVis v, Enemy e, double dt) {
    if (dt <= 0) return;
    final dx = e.x - v.x, dy = e.y - v.y;
    v.vx = ease(v.vx, dx / dt, 14, dt);
    v.vy = ease(v.vy, dy / dt, 14, dt);
    v.gait += math.sqrt(dx * dx + dy * dy);
    v
      ..x = e.x
      ..y = e.y
      ..radius = e.radius
      ..angle = e.angle
      ..timer = e.timer
      ..hpShare = e.maxHp > 0 ? (e.hp / e.maxHp).clamp(0.0, 1.0) : 1
      ..age = v.age + dt;

    // A hit or a throw squashes it; the spring brings it back.
    if (e.flash > v.flash + 1e-6) v.squashSpeed -= 9;
    if (e.stagger > v.stagger + 1e-6) v.squashSpeed -= 12;
    v
      ..flash = e.flash
      ..stagger = e.stagger
      ..flee = e.flee;
    if (e.flee > 0) v.climbing = true;

    v.changed = e.state != v.state;
    if (v.changed) {
      v
        ..state = e.state
        ..stateAge = 0;
    } else {
      v.stateAge += dt;
    }

    // Which way it looks.
    final toPlayer = math.atan2(sim.py - e.y, sim.px - e.x);
    switch (e.kind) {
      case EnemyKind.wireSnake:
        v.face = e.angle;
      case EnemyKind.mosquito:
        if (v.speed > 5) v.face = turnToward(v.face, math.atan2(v.vy, v.vx), 14 * dt);
      case EnemyKind.creeper:
        final rushing = e.state == EnemyRules.creeperRush || e.flee > 0;
        v.face = turnToward(v.face, rushing && v.age > 0.1 ? e.angle : toPlayer, 12 * dt);
      default:
        v.face = turnToward(v.face, faceCamera(e.flee > 0 ? e.angle : toPlayer), 8 * dt);
    }

    // Coming in.
    if (v.drop > 0) {
      v.drop -= dt / dropTime;
      if (v.drop <= 0) {
        v.drop = 0;
        // Landing.
        v.squashSpeed -= 8;
      }
    }
    if (v.climbing && e.flee <= 0) {
      final inside = math.min(math.min(e.x, b.worldWidth - e.x), b.worldHeight - e.y);
      if (inside > 22) v.climbing = false;
    }

    // The spring, in small steps so a slow frame cannot blow it up.
    var left = math.min(dt, 0.1);
    while (left > 0) {
      final h = math.min(left, 1 / 90);
      v.squashSpeed += (-260 * v.squash - 15 * v.squashSpeed) * h;
      v.squash += v.squashSpeed * h;
      left -= h;
    }
    v.squash = v.squash.clamp(-0.8, 0.8);

    if (v.blink > 0) {
      v.blink -= dt;
    } else {
      v.blinkIn -= dt;
      if (v.blinkIn <= 0) {
        v.blink = 0.12;
        v.blinkIn = 1.5 + _random.nextDouble() * 3.5;
      }
    }

    v.inBeam = e.flee <= 0 && (sim.phase == Phase.dark || sim.phase == Phase.silence) && sim.inBeam(e.x, e.y, e.radius);
    v.suffer = ease(v.suffer, v.inBeam ? 1 : 0, 9, dt);

    if (e.kind == EnemyKind.wireSnake) _dragTrail(v);
  }

  /// Each joint is pulled along behind the one in front, like a real cable.
  void _dragTrail(EnemyVis v) {
    final t = v.trail;
    t[0] = v.x;
    t[1] = v.y;
    for (var j = 1; j < joints; j++) {
      final px = t[j * 2 - 2], py = t[j * 2 - 1];
      final dx = t[j * 2] - px, dy = t[j * 2 + 1] - py;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < 1e-4) {
        t[j * 2] = px - math.cos(v.angle) * jointGap;
        t[j * 2 + 1] = py - math.sin(v.angle) * jointGap;
      } else {
        t[j * 2] = px + dx / d * jointGap;
        t[j * 2 + 1] = py + dy / d * jointGap;
      }
    }
  }
}
