import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/game/items/card_moves.dart';
import 'package:up_nepa/rules/upgrade_rules.dart';

void main() {
  group('upgrade cards', () {
    test('every card is inside the design box and none overlap', () {
      const box = Rect.fromLTWH(0, 0, b.worldWidth, b.worldHeight);
      for (var i = 0; i < b.upgradeOfferSize; i++) {
        final r = CardMoves.cardRect(i);
        expect(box.contains(r.topLeft) && box.contains(r.bottomRight - const Offset(0.01, 0.01)), isTrue);
        expect(r.height, greaterThanOrEqualTo(44));
        if (i > 0) expect(r.top, greaterThan(CardMoves.cardRect(i - 1).bottom));
      }
      expect(CardMoves.headingY + CardMoves.headingHeight / 2, lessThanOrEqualTo(CardMoves.cardsTop));
    });

    test('a tap finds the card it is in, and nothing between cards', () {
      for (var i = 0; i < b.upgradeOfferSize; i++) {
        final c = CardMoves.cardRect(i).center;
        expect(CardMoves.cardAt(c.dx, c.dy, b.upgradeOfferSize), i);
        // A card that is not on offer cannot be tapped.
        expect(CardMoves.cardAt(c.dx, c.dy, i), -1);
      }
      final gap = CardMoves.cardRect(0).bottom + CardMoves.cardGap / 2;
      expect(CardMoves.cardAt(270, gap, b.upgradeOfferSize), -1);
      expect(CardMoves.cardAt(CardMoves.cardLeft - 1, CardMoves.cardsTop + 10, b.upgradeOfferSize), -1);
      expect(CardMoves.cardAt(270, CardMoves.cardsTop - 1, b.upgradeOfferSize), -1);
    });

    test('the bounce starts at 0, ends at 1 and overshoots only a little', () {
      expect(CardMoves.bounce(0), 0);
      expect(CardMoves.bounce(1), 1);
      expect(CardMoves.bounce(2), 1);
      var most = 0.0;
      for (var p = 0.0; p <= 1; p += 0.01) {
        final v = CardMoves.bounce(p);
        expect(v, greaterThanOrEqualTo(0));
        if (v > most) most = v;
      }
      expect(most, greaterThan(1));
      expect(most, lessThan(1.2));
    });

    test('cards land one after another, all of them soon', () {
      expect(CardMoves.flyShare(0, 0), 0);
      expect(CardMoves.flyShare(1, 0.2), lessThan(CardMoves.flyShare(0, 0.2)));
      for (var i = 0; i < b.upgradeOfferSize; i++) {
        expect(CardMoves.flyShare(i, CardMoves.allLanded), 1);
      }
      expect(CardMoves.allLanded, lessThan(1));
      // The picked card is home, and the others gone, before the bright time ends.
      expect(CardMoves.landsAt, lessThan(b.afterPickTime));
      expect(CardMoves.fallTime, lessThan(b.afterPickTime));
    });
  });

  group('row of owned upgrades', () {
    test('a full row stays inside its part of the strip', () {
      int full(Upgrade u) => b.upgradeMaxLevel;
      expect(CardMoves.rowLeft + CardMoves.rowWidth(full), lessThanOrEqualTo(CardMoves.rowRight));
      expect(CardMoves.rowMid - CardMoves.rowHeight / 2, greaterThanOrEqualTo(90));
      expect(CardMoves.rowMid + CardMoves.rowHeight / 2, lessThanOrEqualTo(110));
    });

    test('suya and upgrades not owned take no room', () {
      expect(CardMoves.slotWidth(Upgrade.suya, 2), 0);
      expect(CardMoves.slotWidth(Upgrade.bigTorch, 0), 0);
      int some(Upgrade u) => u == Upgrade.mosquitoCoil || u == Upgrade.inverter ? 1 : 0;
      expect(CardMoves.slotLeft(Upgrade.mosquitoCoil, some), CardMoves.rowLeft);
      expect(CardMoves.slotLeft(Upgrade.inverter, some), CardMoves.rowLeft + CardMoves.rowStep);
      expect(CardMoves.rowWidth(some), CardMoves.rowStep + CardMoves.slotWidth(Upgrade.inverter, 1));
    });

    test('the inverter grows a cell for every charge', () {
      expect(
        CardMoves.slotWidth(Upgrade.inverter, 3) - CardMoves.slotWidth(Upgrade.inverter, 2),
        b.inverterChargesPerLevel * CardMoves.chargeStep,
      );
    });
  });
}
