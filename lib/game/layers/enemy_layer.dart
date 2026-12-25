import 'dart:math' as math;
import 'dart:ui';

import '../../rules/enemy_rules.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

const Color _white = Color(0xFFFFFFFF);
const Color _eyes = Color(0xB3FFF6C8);
const Color _mosquitoBody = Color(0xFF10261C);
const Color _mosquitoWing = Color(0xFFBFEFD0);
const Color _creeperStone = Color(0xFF9AA3C7);
const Color _creeperStoneEdge = Color(0xFFE8ECFF);
const Color _creeperDark = Color(0xFF2A0A18);
const Color _creeperTellEdge = Color(0xFFFF9A3D);
const Color _creeperRushEdge = Color(0xFFFF3D5A);
const Color _bigShadeRing = Color(0xFFC9B3FF);
const Color _snakeBody = Color(0xFFE08A2E);
const Color _snakeDark = Color(0xFF4A2A10);
const Color _sparkYellow = Color(0xFFFFE96B);

/// Draws every enemy except the boss, and their eyes in the dark.
///
/// Each kind has its own outline so it reads at a glance: Shades are round
/// and purple, Mosquitoes are specks with wings, a Creeper is tall and thin
/// (pale stone when frozen, dark and red when it runs), a Big Shade is huge
/// with a ring that shows its hit points, a Wire Snake is a wiggly line.
class EnemyLayer extends ViewLayer {
  static const int _snakeJoints = 7;
  static const double _snakeJointGap = 7;

  @override
  void ground(Canvas canvas, SimView v) {
    for (final e in v.sim.enemies) {
      if (!e.active) continue;
      final hit = e.flash > 0;
      switch (e.kind) {
        case EnemyKind.boss:
          break;
        case EnemyKind.shade:
        case EnemyKind.smallShade:
          _shade(canvas, v, e, hit, e.kind == EnemyKind.shade ? 3 : 2);
        case EnemyKind.bigShade:
          _shade(canvas, v, e, hit, 7);
          // What is left of its hit points, as a ring.
          v.stroke
            ..color = _bigShadeRing
            ..strokeWidth = 3;
          canvas.drawArc(
            Rect.fromCircle(center: Offset(e.x, e.y), radius: e.radius + 8),
            -math.pi / 2,
            2 * math.pi * (e.hp / e.maxHp).clamp(0.0, 1.0),
            false,
            v.stroke,
          );
        case EnemyKind.mosquito:
          _mosquito(canvas, v, e, hit);
        case EnemyKind.creeper:
          _creeper(canvas, v, e, hit);
        case EnemyKind.wireSnake:
          _snake(canvas, v, e, hit);
      }
    }
  }

  void _shade(Canvas canvas, SimView v, Enemy e, bool hit, double edge) {
    v.fill.color = hit ? _white : shadeColor;
    canvas.drawCircle(Offset(e.x, e.y), e.radius, v.fill);
    v.stroke
      ..color = shadeEdge
      ..strokeWidth = edge;
    canvas.drawCircle(Offset(e.x, e.y), e.radius, v.stroke);
  }

  void _mosquito(Canvas canvas, SimView v, Enemy e, bool hit) {
    // Two wing ticks that beat fast.
    final beat = math.sin(v.time * 45 + e.wobble) * 4;
    v.stroke
      ..color = _mosquitoWing
      ..strokeWidth = 2;
    canvas.drawLine(Offset(e.x - 2, e.y - 2), Offset(e.x - 11, e.y - 8 + beat), v.stroke);
    canvas.drawLine(Offset(e.x + 2, e.y - 2), Offset(e.x + 11, e.y - 8 + beat), v.stroke);
    v.fill.color = hit ? _white : _mosquitoBody;
    canvas.drawCircle(Offset(e.x, e.y), e.radius * 0.75, v.fill);
    v.stroke.strokeWidth = 1.5;
    canvas.drawCircle(Offset(e.x, e.y), e.radius * 0.75, v.stroke);
  }

  void _creeper(Canvas canvas, SimView v, Enemy e, bool hit) {
    var x = e.x;
    final Color body, edge;
    switch (e.state) {
      case EnemyRules.creeperFrozen:
        body = _creeperStone;
        edge = _creeperStoneEdge;
      case EnemyRules.creeperTell:
        // It shivers just before it runs.
        x += math.sin(v.time * 70) * 2.5;
        body = _creeperDark;
        edge = _creeperTellEdge;
      default:
        body = _creeperDark;
        edge = _creeperRushEdge;
    }
    final w = e.radius * 0.8, h = e.radius * 1.9;
    final shape = RRect.fromLTRBR(x - w, e.y - h, x + w, e.y + h * 0.6, Radius.circular(w));
    v.fill.color = hit ? _white : body;
    canvas.drawRRect(shape, v.fill);
    v.stroke
      ..color = edge
      ..strokeWidth = 3;
    canvas.drawRRect(shape, v.stroke);
    if (e.state == EnemyRules.creeperRush) {
      // Speed lines behind it.
      final bx = -math.cos(e.angle), by = -math.sin(e.angle);
      v.stroke.strokeWidth = 2;
      for (var i = -1; i <= 1; i++) {
        final ox = x - by * i * 7, oy = e.y - h * 0.3 + bx * i * 7;
        canvas.drawLine(Offset(ox + bx * 16, oy + by * 16), Offset(ox + bx * 30, oy + by * 30), v.stroke);
      }
    } else if (e.state == EnemyRules.creeperFrozen) {
      // Shut eyes: it is a statue for now.
      v.stroke.strokeWidth = 2;
      v.stroke.color = _creeperDark;
      canvas.drawLine(Offset(x - 6, e.y - h * 0.5), Offset(x - 2, e.y - h * 0.5), v.stroke);
      canvas.drawLine(Offset(x + 2, e.y - h * 0.5), Offset(x + 6, e.y - h * 0.5), v.stroke);
    }
  }

  /// The snake's body is drawn joint by joint behind its head, wiggling as it
  /// slides and pulled straight while it dashes.
  void _snakeBodyLine(Canvas canvas, SimView v, Enemy e, double wiggle) {
    final dx = math.cos(e.angle), dy = math.sin(e.angle);
    var lastX = e.x, lastY = e.y;
    for (var i = 1; i <= _snakeJoints; i++) {
      final side = math.sin(v.time * 9 + i * 1.3) * wiggle;
      final x = e.x - dx * i * _snakeJointGap - dy * side;
      final y = e.y - dy * i * _snakeJointGap + dx * side;
      canvas.drawLine(Offset(lastX, lastY), Offset(x, y), v.stroke);
      lastX = x;
      lastY = y;
    }
  }

  void _snake(Canvas canvas, SimView v, Enemy e, bool hit) {
    final wiggle = switch (e.state) {
      EnemyRules.snakeDash => 0.5,
      EnemyRules.snakeWarn => 2.0,
      EnemyRules.snakeRest => 1.5,
      _ => 5.0,
    };
    v.stroke
      ..strokeCap = StrokeCap.round
      ..color = _snakeDark
      ..strokeWidth = 9;
    _snakeBodyLine(canvas, v, e, wiggle);
    v.stroke
      ..color = hit ? _white : _snakeBody
      ..strokeWidth = 5;
    _snakeBodyLine(canvas, v, e, wiggle);
    v.stroke.strokeCap = StrokeCap.butt;
    v.fill.color = hit ? _white : _snakeBody;
    canvas.drawCircle(Offset(e.x, e.y), e.radius * 0.7, v.fill);
    v.stroke
      ..color = _snakeDark
      ..strokeWidth = 2;
    canvas.drawCircle(Offset(e.x, e.y), e.radius * 0.7, v.stroke);
  }

  @override
  void cut(Canvas canvas, SimView v) {
    // A sparking snake lights itself up.
    for (final e in v.sim.enemies) {
      if (!e.active || e.kind != EnemyKind.wireSnake || e.state != EnemyRules.snakeWarn) continue;
      v.cutLight(canvas, e.x, e.y, 40 + math.sin(v.time * 40) * 6);
    }
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    if (v.sim.phase == Phase.bright) return;
    for (final e in v.sim.enemies) {
      if (!e.active) continue;
      switch (e.kind) {
        case EnemyKind.boss:
          break;
        case EnemyKind.mosquito:
          // One dim dot.
          v.fill.color = const Color(0x66FFF6C8);
          canvas.drawCircle(Offset(e.x, e.y), 1.6, v.fill);
        case EnemyKind.creeper:
          final y = e.y - e.radius * 0.95;
          if (e.state == EnemyRules.creeperFrozen) {
            // Shut.
            break;
          }
          // Red when it is coming; flickering while it shivers.
          final tell = e.state == EnemyRules.creeperTell;
          final x = e.x + (tell ? math.sin(v.time * 70) * 2.5 : 0);
          v.fill.color = tell && math.sin(v.time * 40) > 0 ? _creeperTellEdge : _creeperRushEdge;
          canvas.drawCircle(Offset(x - 4, y), 2.2, v.fill);
          canvas.drawCircle(Offset(x + 4, y), 2.2, v.fill);
        case EnemyKind.wireSnake:
          _snakeOver(canvas, v, e);
        default:
          // Shades of every size: two pale eyes, sized to the body.
          final k = e.radius / 16;
          v.fill.color = _eyes;
          canvas.drawCircle(Offset(e.x - 5.5 * k, e.y - 2 * k), 2.4 * math.sqrt(k), v.fill);
          canvas.drawCircle(Offset(e.x + 5.5 * k, e.y - 2 * k), 2.4 * math.sqrt(k), v.fill);
      }
    }
  }

  void _snakeOver(Canvas canvas, SimView v, Enemy e) {
    final dx = math.cos(e.angle), dy = math.sin(e.angle);
    switch (e.state) {
      case EnemyRules.snakeWarn:
        // Bright sparks jump off its head, more wildly as the dash gets near.
        final tick = (v.time * 24).floor();
        final grow = 1 - (e.timer / b.snakeWarnTime).clamp(0.0, 1.0);
        v.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 6; i++) {
          final a = (tick * 2.4 + i * 1.047) + math.sin(tick * 1.7 + i) * 0.6;
          final near = e.radius * 0.6, far = e.radius + 8 + 14 * grow + 6 * math.sin(tick * 3.1 + i * 2);
          v.stroke.color = (tick + i).isEven ? _white : _sparkYellow;
          canvas.drawLine(
            Offset(e.x + math.cos(a) * near, e.y + math.sin(a) * near),
            Offset(e.x + math.cos(a) * far, e.y + math.sin(a) * far),
            v.stroke,
          );
        }
        v.stroke.strokeCap = StrokeCap.butt;
        v.fill.color = tick.isEven ? _white : _sparkYellow;
        canvas.drawCircle(Offset(e.x, e.y), 4 + 3 * grow, v.fill);
      case EnemyRules.snakeDash:
        // A live wire: a bright streak, so the dash shows in the dark.
        v.stroke
          ..color = _sparkYellow
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(e.x, e.y), Offset(e.x - dx * 46, e.y - dy * 46), v.stroke);
        v.stroke.strokeCap = StrokeCap.butt;
        v.fill.color = _white;
        canvas.drawCircle(Offset(e.x, e.y), 5, v.fill);
      default:
        // Two small eyes on the head, side by side across its body.
        v.fill.color = _eyes;
        canvas.drawCircle(Offset(e.x - dy * 3.5, e.y + dx * 3.5), 1.8, v.fill);
        canvas.drawCircle(Offset(e.x + dy * 3.5, e.y - dx * 3.5), 1.8, v.fill);
    }
  }
}
