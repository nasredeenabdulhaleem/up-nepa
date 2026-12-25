import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart';
import 'package:up_nepa/game/up_nepa_game.dart';
import 'package:up_nepa/main.dart';

void main() {
  test('play area is portrait and fixed', () {
    expect(worldHeight, greaterThan(worldWidth));
  });

  testWidgets('the app starts and shows the game', (tester) async {
    await tester.pumpWidget(const UpNepaApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(GameWidget<UpNepaGame>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
