import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'game/up_nepa_game.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Both calls do nothing on the web, where the page itself handles this.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const UpNepaApp());
}

class UpNepaApp extends StatelessWidget {
  const UpNepaApp({super.key});

  @override
  Widget build(BuildContext context) {
    // No MaterialApp on purpose: nothing in the game uses stock Flutter styling.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GameWidget<UpNepaGame>.controlled(gameFactory: UpNepaGame.new),
    );
  }
}
