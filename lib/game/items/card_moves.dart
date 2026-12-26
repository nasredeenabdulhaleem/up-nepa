import 'dart:math' as math;
import 'dart:ui';

import '../../rules/upgrade_rules.dart';
import '../balance.dart' as b;

/// Where the upgrade cards and the row of owned upgrades sit, and how they
/// move. Numbers only, no drawing, so it can be tested without a screen.
///
/// Everything is in design units (the 540 x 960 box).
abstract final class CardMoves {
  // ── The three cards. They sit in the lower half, clear of the "UP NEPA!"
  // title at y 400, where a thumb reaches them easily. ───────────────────────
  static const double cardLeft = 24, cardWidth = 492, cardHeight = 136, cardGap = 14;
  static const double cardsTop = 496;
  static const double headingY = 466;
  static const double headingHeight = 40;

  /// Card [i] at rest. A tap inside it picks that card.
  static Rect cardRect(int i) =>
      Rect.fromLTWH(cardLeft, cardsTop + i * (cardHeight + cardGap), cardWidth, cardHeight);

  /// Which of [count] cards is at ([x], [y]), or -1.
  static int cardAt(double x, double y, int count) {
    if (x < cardLeft || x >= cardLeft + cardWidth) return -1;
    for (var i = 0; i < count; i++) {
      final top = cardsTop + i * (cardHeight + cardGap);
      if (y >= top && y < top + cardHeight) return i;
    }
    return -1;
  }

  // ── Flying in ─────────────────────────────────────────────────────────────
  /// Each card starts this long after the one above it…
  static const double flyStagger = 0.09;

  /// …and takes this long to land.
  static const double flyTime = 0.46;

  /// How far below its place a card starts.
  static const double flyDrop = 520;

  /// Seconds after the cards appear by which every one of them has landed.
  static double get allLanded => flyStagger * (b.upgradeOfferSize - 1) + flyTime;

  /// How far card [i] has come, 0 (not yet started) to 1 (landed), [since]
  /// seconds after the cards appeared.
  static double flyShare(int i, double since) => ((since - i * flyStagger) / flyTime).clamp(0.0, 1.0);

  /// Eases 0 to 1 with one overshoot and a settle: a thing landing with a
  /// bounce. Exactly 0 at 0 and 1 at 1.
  static double bounce(double p) {
    if (p <= 0) return 0;
    if (p >= 1) return 1;
    return 1 - math.exp(-6.5 * p) * math.cos(p * 9.5) * (1 - p);
  }

  /// Eases 0 to 1, slow at both ends.
  static double smooth(double p) {
    final c = p.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  // ── Flying out, after the pick ────────────────────────────────────────────
  /// The picked card swells for this long…
  static const double pressTime = 0.13;

  /// …then flies to its place in the row in this long.
  static const double homeTime = 0.42;

  /// When the picked card arrives, in seconds after the pick.
  static const double landsAt = pressTime + homeTime;

  /// The others have dropped off the screen by now.
  static const double fallTime = 0.75;

  // ── The row of owned upgrades: design x 16 to 320, y 90 to 110. ───────────
  static const double rowLeft = 16, rowMid = 100, rowStep = 36, rowHeight = 20;
  static const double rowRight = 320;

  /// Width of one cell for a charge of the inverter in the row.
  static const double chargeStep = 9;

  /// Width of the place [up] takes in the row. Suya is eaten at once and has
  /// no place; an upgrade not yet owned has none either.
  static double slotWidth(Upgrade up, int level) {
    if (up == Upgrade.suya || level <= 0) return 0;
    if (up == Upgrade.inverter) return 26 + level * b.inverterChargesPerLevel * chargeStep + 5;
    return rowStep;
  }

  /// Left edge of the place of [up] in the row, given every upgrade's level.
  static double slotLeft(Upgrade up, int Function(Upgrade) level) {
    var x = rowLeft;
    for (final other in Upgrade.values) {
      if (other == up) break;
      x += slotWidth(other, level(other));
    }
    return x;
  }

  /// Width of the whole row.
  static double rowWidth(int Function(Upgrade) level) {
    var w = 0.0;
    for (final up in Upgrade.values) {
      w += slotWidth(up, level(up));
    }
    return w;
  }
}
