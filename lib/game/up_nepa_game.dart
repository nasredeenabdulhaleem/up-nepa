import 'dart:math' as math;

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../audio/game_audio.dart';
import '../rules/bot.dart';
import '../rules/sim.dart';
import 'balance.dart' as b;
import 'layers/debug_layer.dart';
import 'layers/ui_layer.dart';
import 'settings.dart';
import 'sim_view.dart';

/// Build label shown on the start screen, set by CI with --dart-define=BUILD=...
const String buildLabel = String.fromEnvironment('BUILD', defaultValue: 'dev');

/// Debug only: --dart-define=AUTOPLAY=true lets the test bot play, which is
/// how screenshots are taken without a person at the controls.
const bool autoplay = bool.fromEnvironment('AUTOPLAY');

/// Debug only, with AUTOPLAY: skip this many seconds ahead at start-up, or
/// with a negative number, skip to the first UP NEPA! wave.
const int warp = int.fromEnvironment('WARP');

/// Debug only, with AUTOPLAY: start on this night (before any WARP). Use
/// [b.debugBossNight] with BOSS=true to go straight to the boss.
const int startNight = int.fromEnvironment('NIGHT');
const bool startBoss = bool.fromEnvironment('BOSS');

/// Connects the rules ([GameSim]) to the screen and the controls.
class UpNepaGame extends FlameGame with KeyboardEvents {
  final Settings settings = Settings();
  late final GameAudio audio = GameAudio(settings);

  final GameSim sim = GameSim();
  final SimInput _input = SimInput();
  final SimView view = SimView();

  /// Set by the upgrade cards (or keys 1 to 3) to take an upgrade.
  int? pendingPick;

  bool runPaused = false;

  /// The hidden debug display.
  DebugLayer get debugLayer => view.layers.whereType<DebugLayer>().first;

  /// Pause or carry on. Does nothing when no run is on.
  void togglePause() {
    if (sim.phase != Phase.ready && sim.phase != Phase.gameOver) _setPaused(!runPaused);
  }

  /// Start a run (from the start screen or after game over). Sound may only
  /// begin on a press, so this is also where it is switched on.
  void requestStart() {
    _startRequested = true;
    audio.unlock();
  }

  void _setPaused(bool paused) {
    runPaused = paused;
    // A key pressed just before or during the pause must not pick an upgrade
    // when the game carries on.
    pendingPick = null;
  }

  double _accumulator = 0;

  // Screen shake.
  double _shakeTime = 0, _shakeLength = 1, _shakeSize = 0, _clock = 0;

  // Touch: the first finger moves, a second finger aims.
  int? _movePointer, _aimPointer;
  Offset _moveStart = Offset.zero, _aimStart = Offset.zero;
  double _stickX = 0, _stickY = 0;
  double? _touchAim;

  // Mouse and keyboard. The mouse is remembered as a place on the screen;
  // the ground under it is worked out afresh at every step, so the aim stays
  // true when the camera or the player moves and the mouse does not.
  Offset? _mouseAt;
  bool _startRequested = false;
  final Set<LogicalKeyboardKey> _keys = {};

  @override
  Color backgroundColor() => const Color(0xFF070A20);

  @override
  Future<void> onLoad() async {
    add(view);
    // Neither of these may hold the game up or stop it starting.
    settings.load().then((_) => audio.refresh()).catchError((Object _) {});
    audio.load().catchError((Object _) {});
    if (autoplay && (warp != 0 || startNight > 0)) {
      // These change the rules outside a step, so what they set off is
      // passed on by hand (a step begins by forgetting old events).
      sim.startRun();
      _passOn(0);
      if (startNight > 0) debugAct(() => sim.debugSkipToNight(startNight));
      if (startBoss) debugAct(sim.fillMeter);
      // Play ahead, drawing nothing, so a still picture can be taken of any
      // moment. The view is updated too, so its animations are under way.
      var frame = 0;
      for (var t = 0.0; warp < 0 ? sim.waveRadius < 200 - warp : t < warp; t += b.fixedStep) {
        _step();
        if ((frame++).isOdd) view.update(b.fixedStep * 2);
      }
    }
  }

  /// One fixed step of the rules, with everything that follows from it.
  void _step() {
    _fillInput();
    final idle = sim.phase == Phase.ready || sim.phase == Phase.gameOver;
    sim.step(b.fixedStep, _input);
    _startRequested = false;
    pendingPick = null;
    // A new run is an honest one, unless a debug switch is still on.
    if (idle && sim.phase == Phase.dark) debugTouched = sim.invincible;
    _passOn(0);
  }

  /// True when the debug display (or a debug start-up option) has changed
  /// the rules during this run. Such a run is never kept as a best score.
  bool debugTouched = false;

  /// Let a debug action change the rules between two steps. Whatever it sets
  /// off is passed on at once, because the next step forgets it: without
  /// this, a skipped night had no banner and a boss beaten by the debug
  /// display vanished without its ending.
  void debugAct(void Function() action) {
    final from = sim.events.length;
    action();
    _passOn(from);
    debugTouched = true;
  }

  /// Tell the picture and the sound about the rules' events from number
  /// [from] on.
  void _passOn(int from) {
    final events = sim.events;
    for (var i = from; i < events.length; i++) {
      final event = events[i];
      switch (event) {
        case SimEvent.upNepa:
          if (sim.hugeUpNepa) {
            _shake(b.shakeHugeUpNepa, b.shakeHugeUpNepaTime);
          } else {
            _shake(b.shakeUpNepa, b.shakeUpNepaTime);
          }
        case SimEvent.playerHit:
          _shake(b.shakeHit, b.shakeHitTime);
        case SimEvent.bossSlam:
          _shake(b.shakeBossSlam, b.shakeBossSlamTime);
        default:
      }
      view.event(event);
      audio.event(event, sim);
    }
  }

  Offset get shakeOffset {
    if (_shakeTime <= 0) return Offset.zero;
    final size = _shakeSize * (_shakeTime / _shakeLength);
    return Offset(math.sin(_clock * 71) * size, math.cos(_clock * 53) * size);
  }

  void _shake(double size, double time) {
    // A small shake never cuts a bigger one short.
    if (_shakeTime > 0 && _shakeSize * (_shakeTime / _shakeLength) > size) return;
    _shakeSize = size;
    _shakeTime = _shakeLength = time;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _clock += dt;
    if (_shakeTime > 0) _shakeTime -= dt;
    audio.update(dt, sim, paused: runPaused);
    if (runPaused) return;

    // The rules always advance in fixed steps, so the game plays the same at
    // any frame rate. Long gaps (a hidden tab) are dropped, not replayed.
    _accumulator += math.min(dt, 0.1);
    while (_accumulator >= b.fixedStep) {
      _accumulator -= b.fixedStep;
      _step();
    }
  }

  void _fillInput() {
    if (autoplay) {
      botThink(sim, _input);
      _input.start = sim.phase == Phase.ready;
      return;
    }
    var mx = _stickX, my = _stickY;
    if (_keys.contains(LogicalKeyboardKey.keyA) || _keys.contains(LogicalKeyboardKey.arrowLeft)) mx -= 1;
    if (_keys.contains(LogicalKeyboardKey.keyD) || _keys.contains(LogicalKeyboardKey.arrowRight)) mx += 1;
    if (_keys.contains(LogicalKeyboardKey.keyW) || _keys.contains(LogicalKeyboardKey.arrowUp)) my -= 1;
    if (_keys.contains(LogicalKeyboardKey.keyS) || _keys.contains(LogicalKeyboardKey.arrowDown)) my += 1;
    double? aim = _touchAim;
    final mouse = _mouseAt;
    if (aim == null && mouse != null) {
      final ground = view.groundAt(mouse);
      aim = math.atan2(ground.dy - sim.py, ground.dx - sim.px);
    }
    _input
      ..moveX = mx
      ..moveY = my
      ..aimAngle = aim
      ..pick = pendingPick
      ..start = _startRequested;
  }

  // ── Pointer input, sent by the Listener in main.dart ──────────────────────

  void pointerDown(PointerDownEvent e) {
    // Layers (upgrade cards, the debug display) get the first chance.
    final w = view.toDesign(e.localPosition);
    for (final l in view.layers.reversed) {
      if (l.tap(view, w.dx, w.dy)) return;
    }
    // (While the run is paused the pause screen takes every tap, so from
    // here on the game is either running or waiting to start.)
    if (sim.phase == Phase.ready || sim.phase == Phase.gameOver) {
      requestStart();
    }
    if (e.kind == PointerDeviceKind.mouse) {
      _mouseAt = e.localPosition;
      return;
    }
    // A finger on the screen switches off mouse aim.
    _mouseAt = null;
    if (_movePointer == null) {
      _movePointer = e.pointer;
      _moveStart = e.localPosition;
      _stickX = _stickY = 0;
    } else if (_aimPointer == null) {
      _aimPointer = e.pointer;
      _aimStart = e.localPosition;
    }
  }

  void pointerMove(PointerEvent e) {
    if (e.kind == PointerDeviceKind.mouse) {
      _mouseAt = e.localPosition;
      return;
    }
    if (e.pointer == _movePointer) {
      var d = (e.localPosition - _moveStart) / b.stickRadius;
      if (d.distance > 1) {
        d = d / d.distance;
        // Let the stick follow the thumb, so reversing direction is instant.
        _moveStart = e.localPosition - d * b.stickRadius;
      }
      _stickX = d.dx;
      _stickY = d.dy;
    } else if (e.pointer == _aimPointer) {
      final d = e.localPosition - _aimStart;
      if (d.distance >= b.aimDeadZone) _touchAim = math.atan2(d.dy, d.dx);
    }
  }

  void pointerUp(PointerEvent e) {
    // Some browsers (Safari on a phone) only let sound begin when a press
    // ends, not when it lands.
    audio.wake();
    if (e.pointer == _movePointer) {
      _movePointer = null;
      _stickX = _stickY = 0;
    } else if (e.pointer == _aimPointer) {
      _aimPointer = null;
      _touchAim = null;
    }
  }

  // ── Keyboard ──────────────────────────────────────────────────────────────

  /// Every key the game uses. Anything else is left to the browser.
  static final Set<LogicalKeyboardKey> gameKeys = {
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.keyP,
    LogicalKeyboardKey.backquote,
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.enter,
  };

  @override
  KeyEventResult onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    _keys
      ..clear()
      ..addAll(keysPressed);
    final key = event.logicalKey;
    if (!gameKeys.contains(key)) return KeyEventResult.ignored;
    // With Ctrl, Alt or the command key held it is a browser shortcut.
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed || keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      // With the settings panel open, keys only close it.
      final ui = view.layers.whereType<UiLayer>().first;
      if (ui.settingsOpen) {
        if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.enter) ui.settingsOpen = false;
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.keyP) {
        togglePause();
      } else if (key == LogicalKeyboardKey.backquote) {
        debugLayer.toggle();
      } else if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.digit3) {
        // Only while the cards are up and the game is running.
        if (!runPaused && sim.choosing) {
          pendingPick = key == LogicalKeyboardKey.digit1 ? 0 : (key == LogicalKeyboardKey.digit2 ? 1 : 2);
        }
      } else if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
        if (runPaused) {
          _setPaused(false);
        } else if (sim.phase == Phase.ready || sim.phase == Phase.gameOver) {
          requestStart();
        }
      }
    }
    return KeyEventResult.handled;
  }

  @override
  void lifecycleStateChange(AppLifecycleState state) {
    super.lifecycleStateChange(state);
    // Leaving the tab or the app pauses the run and lets go of every control.
    audio.refresh(hidden: state != AppLifecycleState.resumed);
    if (state != AppLifecycleState.resumed) {
      _keys.clear();
      _movePointer = _aimPointer = null;
      _stickX = _stickY = 0;
      _touchAim = null;
      if (sim.phase != Phase.ready && sim.phase != Phase.gameOver) _setPaused(true);
    }
  }
}
