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

class UpNepaApp extends StatefulWidget {
  const UpNepaApp({super.key});

  @override
  State<UpNepaApp> createState() => _UpNepaAppState();
}

class _UpNepaAppState extends State<UpNepaApp> {
  final UpNepaGame _game = UpNepaGame();

  @override
  Widget build(BuildContext context) {
    // No MaterialApp on purpose: nothing in the game uses stock Flutter styling.
    // Raw pointer events go straight to the game, which keeps multi-touch simple.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _game.pointerDown,
        onPointerMove: _game.pointerMove,
        onPointerHover: _game.pointerMove,
        onPointerUp: _game.pointerUp,
        onPointerCancel: _game.pointerUp,
        child: GameWidget<UpNepaGame>(game: _game),
      ),
    );
  }
}
