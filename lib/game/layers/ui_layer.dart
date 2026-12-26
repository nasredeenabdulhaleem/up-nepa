import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../platform.dart';
import '../sim_view.dart';
import '../ui/kit.dart';
import '../ui/layout.dart';
import '../ui/share.dart';
import '../ui/start_life.dart';
import '../ui/teaching.dart';
import '../ui/title.dart';
import '../up_nepa_game.dart';
import 'view_layer.dart';

/// A rounded bar behind a line of words, rebuilt only when its size changes.
class _Pill {
  RRect _shape = RRect.zero, _edge = RRect.zero;
  double _w = -1, _y = -1;

  void fit(double cx, double cy, double width, double height) {
    if (width == _w && cy == _y) return;
    _w = width;
    _y = cy;
    final r = Rect.fromCenter(center: Offset(cx, cy), width: width, height: height);
    _shape = RRect.fromRectAndRadius(r, Radius.circular(height / 2));
    _edge = RRect.fromRectAndRadius(r.inflate(3), Radius.circular(height / 2 + 3));
  }

  void draw(Canvas canvas, Paint fill, Color face, Color edge) {
    fill.color = edge;
    canvas.drawRRect(_edge, fill);
    fill.color = face;
    canvas.drawRRect(_shape, fill);
  }
}

/// Big numbers and headlines with a fat ink outline and a thick underside.
class _Outlined {
  _Outlined(double size, Color color, {this.depth = 5})
    : _back = Label(
        TextStyle(
          fontFamily: gameFont,
          fontSize: size,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = size * 0.16
            ..strokeJoin = StrokeJoin.round
            ..color = inkBlue,
        ),
      ),
      _front = Label(lettering(size, color, shadow: false));

  final double depth;
  final Label _back, _front;

  double get width => _front.width;

  void set(String text) {
    _back.set(text);
    _front.set(text);
  }

  void draw(Canvas canvas, double x, double y, double scale) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(scale);
    _back.draw(canvas, 0, depth);
    _back.draw(canvas, 0, 0);
    _front.draw(canvas, 0, 0);
    canvas.restore();
  }
}

enum _Banner { night, boss, overtime }

/// The interface: HUD, the start, pause, settings and game over screens, and
/// the few words that teach the game. Everything here is in the 540 x 960
/// design box; full-screen sheets cover the whole visible screen.
class UiLayer extends ViewLayer {
  static const double _cx = b.worldWidth / 2;

  // ── Drawing-only numbers ──────────────────────────────────────────────────
  /// Where the HUD's dark veil ends. It is strongest at the top of the screen.
  static const double _veilBottom = 112;
  static const double _heartX = 26, _heartGap = 30, _hudRowY = 26, _heartSize = 11.5;

  /// How long a night banner stays, and how fast it pops in and out.
  static const double _bannerTime = 2.6, _bannerPop = 0.22;

  /// The meter counts as "nearly full" from here.
  static const double _nearlyFull = 0.8;

  /// The start screen camera wanders this far from its place, in world units.
  static const double _driftX = 16, _driftY = 10;

  /// Where the camera looks during play.
  static const double _camX = 270, _camY = 540;

  /// How fast the camera drifts out on the start screen and comes home when
  /// a run starts, per second (home within about a third of a second).
  static const double _driftOut = 1.2, _driftHome = 14;

  /// Seconds the start screen's light takes to die when a run starts.
  static const double _lifeFade = 0.5;

  /// Seconds the score takes to count up on the results screen, after a beat.
  static const double _countDelay = 0.35, _countTime = 1.0;

  /// How long "Copied!" stays on the share button.
  static const double _noteTime = 1.8;

  static const Color _sheet = Color(0xC40B1030);

  // ── Paints and shapes, built once ─────────────────────────────────────────
  final Paint _veil = Paint();
  double _veilTop = double.nan;

  /// The HUD's veil for a screen whose visible top is at [top] (0, or less
  /// on a long phone). Over the HUD it is always the same; above the design
  /// box it thins out towards the top of the screen, so a long phone shows
  /// the street there and not a flat dark band.
  static ui.Shader veilShader(double top) {
    if (top > -1) {
      return ui.Gradient.linear(
        Offset.zero,
        const Offset(0, _veilBottom),
        const [Color(0xF20B1030), Color(0xCC0B1030), Color(0x000B1030)],
        const [0, 0.64, 1],
      );
    }
    final span = _veilBottom - top;
    return ui.Gradient.linear(
      Offset(0, top),
      const Offset(0, _veilBottom),
      const [Color(0x590B1030), Color(0xF20B1030), Color(0xCC0B1030), Color(0x000B1030)],
      [0, -top / span, (0.64 * _veilBottom - top) / span, 1],
    );
  }

  /// A light shade behind the words of the start screen. The yard must show
  /// through it: this is the first thing a player sees.
  final Paint _startShade = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(0, b.worldHeight),
      const [Color(0x800B1030), Color(0x1F0B1030), Color(0x000B1030), Color(0x000B1030), Color(0x990B1030)],
      const [0, 0.3, 0.46, 0.8, 0.97],
    );
  final Paint _fill = Paint();
  final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static const Rect _bar = SimView.meterBar;
  static final RRect _meterEdge = RRect.fromRectAndRadius(_bar.inflate(3), const Radius.circular(10));
  static final RRect _meterWell = RRect.fromRectAndRadius(_bar, const Radius.circular(7));
  static final RRect _meterInner = RRect.fromRectAndRadius(_bar.deflate(2.5), const Radius.circular(5));
  static final RRect _nightPlate = RRect.fromRectAndRadius(
    Rect.fromCenter(center: const Offset(_cx, _hudRowY), width: 150, height: 32),
    const Radius.circular(16),
  );

  /// A slanted streak of light that slides along the meter's fill.
  final Path _glint = Path()
    ..moveTo(0, _bar.bottom)
    ..lineTo(10, _bar.top)
    ..lineTo(24, _bar.top)
    ..lineTo(14, _bar.bottom)
    ..close();

  // ── Words ─────────────────────────────────────────────────────────────────
  final Label _night = Label(lettering(23, cream, spacing: 1));
  final Label _score = Label(lettering(30, const Color(0xFFFFFFFF)));
  final Label _unitsLight = Label(lettering(15, const Color(0xFFFFFFFF), spacing: 0.5));
  final Label _unitsDark = Label(lettering(15, const Color(0xFF3A2606), shadow: false, spacing: 0.5));
  final Label _teach = Label(lettering(21, const Color(0xFFFFFFFF)));
  final Label _breathe = Label(lettering(21, paleBlue), 'Breathe…');
  final Label _bannerText = Label(lettering(24, warmYellow, spacing: 1));
  final Label _bannerHot = Label(lettering(22, const Color(0xFFFFB37A), spacing: 0.5));
  final _Pill _stripPill = _Pill();

  static final TextStyle _onYellow = TextStyle(
    fontFamily: gameFont,
    color: const Color(0xFF2A1B05),
    shadows: const [Shadow(color: Color(0x99FFF6C8), offset: Offset(0, 2))],
  );
  final Label _playWord = Label(_onYellow.copyWith(fontSize: 56, letterSpacing: 2), 'PLAY');
  final Label _againWord = Label(_onYellow.copyWith(fontSize: 42, letterSpacing: 1), 'PLAY AGAIN');
  final Label _carryWord = Label(_onYellow.copyWith(fontSize: 42, letterSpacing: 1), 'CARRY ON');
  final Label _doneWord = Label(_onYellow.copyWith(fontSize: 36, letterSpacing: 1), 'DONE');
  final Label _settingsWord = Label(lettering(30, const Color(0xFFFFFFFF), spacing: 1), 'SETTINGS');
  final Label _shareWord = Label(lettering(30, const Color(0xFFFFFFFF), spacing: 1), 'SHARE');
  final Label _shareNote = Label(lettering(27, cream));

  final Label _tagline = Label(lettering(22, cream), 'Survive the night. Bring back the light.');
  final Label _howTo = Label(lettering(20, paleBlue));
  final Label _howTo2 = Label(lettering(20, paleBlue));
  final Label _build = Label(lettering(16, const Color(0xB3B8C0FF)), 'build $buildLabel');
  final Label _bestWord = Label(lettering(24, const Color(0xFFFFFFFF)));
  final Label _bestNights = Label(lettering(24, const Color(0xFFFFFFFF)));
  final _Pill _bestPill = _Pill();

  final _Outlined _paused = _Outlined(64, cream)..set('PAUSED');
  final Label _pauseHint = Label(lettering(19, paleBlue), 'P or Esc carries on');
  final _Outlined _settingsTitle = _Outlined(46, warmYellow, depth: 4)..set('SETTINGS');
  final List<Label> _rowWords = [
    Label(lettering(25, const Color(0xFFFFFFFF)), 'Music'),
    Label(lettering(25, const Color(0xFFFFFFFF)), 'Sound'),
    Label(lettering(25, const Color(0xFFFFFFFF)), 'Vibration'),
    Label(lettering(25, const Color(0xFFFFFFFF)), 'Less flashing & shaking'),
  ];

  final _Outlined _overTitle = _Outlined(46, const Color(0xFFFFFFFF), depth: 4)..set('THE DARK GOT YOU');
  final Label _scoreWord = Label(lettering(22, paleBlue, spacing: 4), 'SCORE');
  final _Outlined _bigScore = _Outlined(100, warmYellow, depth: 7);
  final Label _bestLine = Label(lettering(24, paleBlue));
  final Label _newBest = Label(lettering(30, const Color(0xFFFFFFFF), spacing: 1), 'NEW BEST!');
  final Label _survived = Label(lettering(32, const Color(0xFFFFFFFF)));
  final Label _cheer = Label(lettering(20, paleBlue));

  // ── Buttons and panels ────────────────────────────────────────────────────
  final UiButton _play = UiButton(UiLayout.play, radius: 30, depth: 10);
  final UiButton _gear = UiButton(UiLayout.gear, look: ButtonLook.blue, radius: 18, depth: 6);
  final UiButton _carryOn = UiButton(UiLayout.carryOn, radius: 28, depth: 10);
  final UiButton _pauseSettings = UiButton(UiLayout.pauseSettings, look: ButtonLook.blue);
  final UiButton _done = UiButton(UiLayout.done);
  final UiButton _again = UiButton(UiLayout.playAgain, radius: 30, depth: 10);
  final UiButton _share = UiButton(UiLayout.share, look: ButtonLook.blue, radius: 20);
  final UiButton _overGear = UiButton(UiLayout.resultsGear, look: ButtonLook.blue, radius: 20);
  final Panel _pauseCard = Panel(UiLayout.pauseCard);
  final Panel _settingsCard = Panel(UiLayout.settingsCard);
  final Panel _resultsCard = Panel(UiLayout.resultsCard);
  final List<UiSwitch> _switches = [
    for (var i = 0; i < UiLayout.settingsRows; i++) UiSwitch(UiLayout.settingsSwitch(i)),
  ];
  final List<RRect> _rowShapes = [
    for (var i = 0; i < UiLayout.settingsRows; i++)
      RRect.fromRectAndRadius(UiLayout.settingsRow(i), const Radius.circular(18)),
  ];
  static final RRect _resultsClip = RRect.fromRectAndRadius(UiLayout.resultsCard, const Radius.circular(28));
  static final RRect _stamp = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: 216, height: 50),
    const Radius.circular(14),
  );
  static final RRect _stampEdge = RRect.fromRectAndRadius(
    Rect.fromCenter(center: const Offset(0, 3), width: 224, height: 64),
    const Radius.circular(18),
  );

  /// Where the stars of a best score twinkle, from the middle of the number.
  static const List<double> _starX = [-176, 172, -150, 156, -84, 96];
  static const List<double> _starY = [-34, -46, 36, 28, -74, -80];

  final TitleLogo _logo = TitleLogo();
  final StartLife _life = StartLife();

  // ── State ─────────────────────────────────────────────────────────────────
  /// The first-run teaching.
  final Teaching teaching = Teaching();

  /// True while the settings panel is up. It swallows every tap.
  bool settingsOpen = false;
  bool _settingsFromPause = false;

  /// The screen the panel was opened over, when not the pause screen.
  Phase _settingsOver = Phase.ready;

  /// Does the sharing; a test can put its own in.
  Future<ShareOutcome> Function(String text) sharer = shareOrCopy;

  /// True when the run that just ended beat the best score. Decided at the
  /// moment of game over, before the result is recorded.
  bool newBest = false;

  double _readyTime = 0;

  /// How far the camera has wandered from its place, 0 (home) to 1.
  double _drift = 0;

  /// How much of the start screen's light and life is there, 0 to 1.
  double _lifeAmount = 1;

  // HUD.
  int _nightSeen = -1, _heartsSeen = 0, _meterSeen = -1, _targetSeen = -1, _scoreSeen = 0;
  bool _litSeen = false;

  // The numbers last written into words, so words are only rebuilt on a change.
  int _scoreWritten = -1, _bestWritten = -1, _bestNightsWritten = -1;
  double _scoreShown = 0, _scoreBump = 9, _nightBump = 9, _unitsBump = 9, _meterShown = 0;
  final List<double> _heartLost = List.filled(b.playerHearts, 9);
  final List<double> _heartBack = List.filled(b.playerHearts, 9);

  // Words in play.
  double _bannerAge = _bannerTime;
  _Banner _banner = _Banner.night;
  double _lastX = 0, _lastY = 0;
  TeachStep? _teachShown;
  double _teachAge = 0;

  // Game over.
  int _countShown = -1;
  int _prevBest = 0;
  double _noteLeft = 0;
  bool _shareArmed = false, _routeOn = false;

  static bool _isPaused(SimView v) => v.game.runPaused && v.sim.phase != Phase.ready && v.sim.phase != Phase.gameOver;

  static bool _isLit(Phase p) => p == Phase.wave || p == Phase.bright || p == Phase.fading;

  /// The one line the interface may say in the strip below the HUD is free:
  /// a run is on, in the dark, and the boss (whose bar lives there) is away.
  static bool _stripFree(GameSim sim) => sim.phase == Phase.dark && sim.bossRules.boss == null;

  // ── Things that happen ────────────────────────────────────────────────────

  @override
  void event(SimEvent e, SimView v) {
    final sim = v.sim, settings = v.settings;
    switch (e) {
      case SimEvent.gameOver:
        _prevBest = settings.best;
        // A run the debug display helped along is shown, but never kept.
        final honest = !v.game.debugTouched;
        newBest = honest && sim.score > _prevBest;
        if (honest) settings.record(sim.score, sim.nightsSurvived);
        _countShown = -1;
        _noteLeft = 0;
        _disarmShare();
        _survived.set(survivedLine(sim.nightsSurvived));
        _bestLine.set('Best ${settings.best}');
        _cheer.set(_cheerFor(sim.nightsSurvived, newBest));
      case SimEvent.nightStart:
        _bannerAge = 0;
        if (sim.night == b.bossFirstNight) {
          _banner = _Banner.boss;
          _bannerHot.set('NIGHT ${sim.night}: SOMETHING BIG IS COMING');
        } else if (sim.night == b.bossFirstNight + 1) {
          _banner = _Banner.overtime;
          _bannerHot.set('OVERTIME! How long can you last?');
        } else {
          _banner = _Banner.night;
          _bannerText.set(sim.overtime ? 'OVERTIME ${sim.night}' : 'NIGHT ${sim.night}');
        }
        if (sim.score == 0 && sim.nightsSurvived == 0) {
          // A new run.
          _scoreShown = 0;
          if (!settings.taught) teaching.reset();
          _lastX = sim.px;
          _lastY = sim.py;
        }
      case SimEvent.unitPickup:
        _unitsBump = 0;
      default:
    }
    if (!settings.taught) {
      teaching.event(e);
      _teachingMayBeOver(v);
    }
  }

  void _teachingMayBeOver(SimView v) {
    if (!teaching.done || v.settings.taught) return;
    v.settings.taught = true;
    v.settings.save();
  }

  static String _cheerFor(int nights, bool best) {
    if (best) return 'Your brightest run yet!';
    if (nights <= 0) return 'The first night is the hardest.';
    if (nights < b.bossFirstNight) return 'The light always comes back.';
    return 'The whole street heard about this one.';
  }

  @override
  void update(double dt, SimView v) {
    _easeStartLight(dt, v);
    final sim = v.sim, game = v.game;
    final paused = _isPaused(v);

    // Buttons report a press a moment after it lands, so the press shows.
    if (_play.update(dt) && sim.phase == Phase.ready && !settingsOpen) game.requestStart();
    if (_gear.update(dt) && sim.phase == Phase.ready) openSettings(v);
    if (_overGear.update(dt) && sim.phase == Phase.gameOver) openSettings(v);
    if (_carryOn.update(dt) && paused && !settingsOpen) game.togglePause();
    if (_pauseSettings.update(dt) && paused) openSettings(v);
    if (_done.update(dt)) settingsOpen = false;
    if (_again.update(dt) && sim.phase == Phase.gameOver && !settingsOpen) game.requestStart();
    _share.update(dt);

    // The panel closes by itself if the screen under it has gone (a key
    // started the run, or carried on from the pause).
    if (settingsOpen && (_settingsFromPause ? !paused : sim.phase != _settingsOver)) settingsOpen = false;
    if (settingsOpen) {
      final s = v.settings;
      _switches[0].update(dt, s.music);
      _switches[1].update(dt, s.sound);
      _switches[2].update(dt, s.vibration);
      _switches[3].update(dt, s.calm);
    }

    final ready = sim.phase == Phase.ready;
    if (ready) {
      _readyTime += dt;
      _lifeAmount = 1;
    } else {
      _readyTime = 0;
      // The start screen's light dies away quickly as the run begins.
      _lifeAmount = math.max(0, _lifeAmount - dt / _lifeFade);
    }
    _moveCamera(dt, v, wander: ready && !v.settings.calm);
    if (sim.phase != Phase.gameOver) {
      _disarmShare();
    } else if (_noteLeft > 0) {
      _noteLeft -= dt;
    }

    _updateHud(dt, v);
    if (!paused) _updateWords(dt, v);
  }

  /// The camera wanders a little while nothing is at stake, and glides home
  /// (quickly, but never in one jump) when a run starts.
  void _moveCamera(double dt, SimView v, {required bool wander}) {
    if (!wander && _drift == 0) return;
    final rate = wander ? _driftOut : _driftHome;
    _drift += ((wander ? 1 : 0) - _drift) * (1 - math.exp(-dt * rate));
    if (!wander && _drift < 0.01) _drift = 0;
    v.cam
      ..targetX = _camX + _drift * _driftX * math.sin(v.time * 0.21)
      ..targetY = _camY + _drift * _driftY * math.sin(v.time * 0.16 + 1);
  }

  // ── The start screen's light and life ─────────────────────────────────────

  // The logo's bulb stutters on, but the light it throws over the yard is
  // big, so that light rises smoothly: nothing large may blink quickly.
  double _bulbGlow = 0, _lettersGlow = 0;

  void _easeStartLight(double dt, SimView v) {
    final calm = v.settings.calm;
    final k = 1 - math.exp(-dt * 5);
    _bulbGlow += ((TitleLogo.bulbLit(_readyTime, calm: calm) ? 1 : 0) - _bulbGlow) * k;
    _lettersGlow += (TitleLogo.lettersLit(_readyTime, calm: calm) - _lettersGlow) * k;
  }

  double _bulbShare(SimView v) => _bulbGlow;

  double _lettersShare(SimView v) => _lettersGlow;

  /// True while the yard still has the start screen's light on it: on the
  /// start screen, and for a moment after as it fades.
  bool _lifeOn(SimView v) => _lifeAmount > 0 && (v.sim.phase == Phase.ready || v.sim.phase == Phase.dark);

  @override
  void lights(Lights l, SimView v) {
    if (!_lifeOn(v)) return;
    final ready = v.sim.phase == Phase.ready;
    // Once the run is on, the title is gone and only the fading light is left.
    _life.lights(
      l,
      ready ? _bulbShare(v) : 1,
      ready ? _lettersShare(v) : 1,
      v.time,
      _lifeAmount,
      calm: v.settings.calm,
    );
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    if (!_lifeOn(v)) return;
    final ready = v.sim.phase == Phase.ready;
    _life.groundGlow(canvas, ready ? _bulbShare(v) : 1, ready ? _lettersShare(v) : 1, _lifeAmount);
  }

  @override
  void build(Scene3 s, SimView v) {
    if (_lifeOn(v)) _life.build(s, v.time, _lifeAmount);
  }

  void _updateHud(double dt, SimView v) {
    final sim = v.sim;
    _scoreBump += dt;
    _nightBump += dt;
    _unitsBump += dt;
    for (var i = 0; i < b.playerHearts; i++) {
      _heartLost[i] += dt;
      _heartBack[i] += dt;
    }
    if (sim.phase == Phase.ready) return;

    if (sim.hearts != _heartsSeen) {
      for (var i = 0; i < b.playerHearts; i++) {
        if (i >= sim.hearts && i < _heartsSeen) _heartLost[i] = 0;
        if (i < sim.hearts && i >= _heartsSeen) _heartBack[i] = -0.07 * (i - _heartsSeen);
      }
      _heartsSeen = sim.hearts;
    }
    if (sim.night != _nightSeen) {
      _nightSeen = sim.night;
      _night.set(sim.overtime ? 'OVERTIME ${sim.night}' : 'NIGHT ${sim.night}');
      _nightBump = 0;
    }
    if (sim.score != _scoreSeen) {
      if (sim.score > _scoreSeen) _scoreBump = 0;
      _scoreSeen = sim.score;
    }
    // The score on the screen runs after the real one.
    final gap = sim.score - _scoreShown;
    _scoreShown = gap.abs() < 0.6 ? sim.score.toDouble() : _scoreShown + gap * math.min(1, dt * 9);
    final whole = _scoreShown.round();
    if (whole != _scoreWritten) {
      _scoreWritten = whole;
      _score.set('$whole');
    }

    final lit = _isLit(sim.phase);
    final share = lit ? 1.0 : (sim.meter / sim.meterTarget).clamp(0.0, 1.0);
    _meterShown += (share - _meterShown) * math.min(1, dt * 8);
    if (sim.meter != _meterSeen || sim.meterTarget != _targetSeen || lit != _litSeen) {
      _meterSeen = sim.meter;
      _targetSeen = sim.meterTarget;
      _litSeen = lit;
      final words = lit ? 'UP NEPA!' : '${sim.meter} / ${sim.meterTarget} UNITS';
      _unitsLight.set(words);
      _unitsDark.set(words);
    }
  }

  void _updateWords(double dt, SimView v) {
    final sim = v.sim;
    if (sim.phase != Phase.ready && sim.phase != Phase.gameOver) _bannerAge += dt;
    final moved = math.min(
      30.0,
      math.sqrt((sim.px - _lastX) * (sim.px - _lastX) + (sim.py - _lastY) * (sim.py - _lastY)),
    );
    _lastX = sim.px;
    _lastY = sim.py;
    if (v.settings.taught || !_stripFree(sim) || _bannerAge < _bannerTime) return;
    teaching.update(dt, moved);
    _teachingMayBeOver(v);
    if (teaching.step != _teachShown) {
      _teachShown = teaching.step;
      _teachAge = 0;
      _teach.set(Teaching.words(teaching.step, computer: onComputer));
    }
    _teachAge += dt;
  }

  // ── Taps ──────────────────────────────────────────────────────────────────

  /// Open the settings panel over the start screen or the pause screen.
  void openSettings(SimView v) {
    settingsOpen = true;
    _settingsFromPause = _isPaused(v);
    _settingsOver = v.sim.phase;
    final s = v.settings;
    _switches[0].snap(s.music);
    _switches[1].snap(s.sound);
    _switches[2].snap(s.vibration);
    _switches[3].snap(s.calm);
  }

  @override
  bool tap(SimView v, double x, double y) {
    final sim = v.sim;
    if (settingsOpen) {
      _tapSettings(v, x, y);
      return true;
    }
    if (_isPaused(v)) {
      // The pause screen stands alone: only its buttons do anything.
      if (_carryOn.hit(x, y)) {
        _carryOn.press();
        v.game.audio.click();
      } else if (_pauseSettings.hit(x, y)) {
        _pauseSettings.press();
        v.game.audio.click();
      }
      return true;
    }
    switch (sim.phase) {
      case Phase.ready:
        // The gear is small and sits where "tap anywhere to play" is all
        // around it, so a near miss still counts as the gear.
        if (UiLayout.gear.inflate(UiLayout.gearReach).contains(Offset(x, y))) {
          _gear.press();
          // Sound may only begin inside a press. It is switched on first, or
          // this very click would be the one sound nobody hears.
          v.game.audio.unlock();
          v.game.audio.click();
          return true;
        }
        if (_play.hit(x, y)) {
          _play.press();
          // The run starts when the button has had time to go down.
          v.game.audio.unlock();
          v.game.audio.click();
          return true;
        }
        // A tap anywhere else starts the run too: the game does that.
        return false;
      case Phase.gameOver:
        // The results stay until Play Again is pressed (or Space or Enter):
        // a tap that misses a button does nothing. For a moment after the
        // fall nothing at all can be pressed, so a thumb that was steering
        // does not share or restart by accident.
        if (sim.phaseTime <= b.gameOverLock) return true;
        if (UiLayout.share.inflate(10).contains(Offset(x, y))) {
          _armShare(v);
          v.game.audio.click();
        } else if (_again.hit(x, y)) {
          _again.press();
          v.game.audio.click();
        } else if (UiLayout.resultsGear.inflate(8).contains(Offset(x, y))) {
          _overGear.press();
          v.game.audio.click();
        }
        return true;
      default:
        return false;
    }
  }

  void _tapSettings(SimView v, double x, double y) {
    if (_done.hit(x, y)) {
      _done.press();
      v.game.audio.click();
      return;
    }
    final s = v.settings;
    final at = Offset(x, y);
    for (var i = 0; i < UiLayout.settingsRows; i++) {
      if (!UiLayout.settingsRow(i).contains(at)) continue;
      switch (i) {
        case 0:
          s.music = !s.music;
        case 1:
          s.sound = !s.sound;
        case 2:
          s.vibration = !s.vibration;
        default:
          s.calm = !s.calm;
      }
      // Kept and heard at once.
      s.save();
      v.game.audio.refresh();
      v.game.audio.click();
      return;
    }
  }

  // ── Sharing ───────────────────────────────────────────────────────────────

  /// Browsers only open the share sheet from a finished press, so the share
  /// button acts when the finger lifts, not when it lands.
  void _armShare(SimView v) {
    if (_shareArmed) return;
    if (!_routeOn) {
      try {
        GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
        _routeOn = true;
      } catch (_) {
        // No pointer service (a plain test): act at once.
        shareNow(v.sim.nightsSurvived);
        return;
      }
    }
    _shareArmed = true;
    _share.held = true;
    _shareNights = v.sim.nightsSurvived;
  }

  int _shareNights = 0;

  void _disarmShare() {
    _shareArmed = false;
    _share.held = false;
  }

  void _onPointer(PointerEvent e) {
    if (!_shareArmed) return;
    if (e is PointerUpEvent) {
      _disarmShare();
      shareNow(_shareNights);
    } else if (e is PointerCancelEvent) {
      _disarmShare();
    }
  }

  /// Share the result, or copy it. Never throws, never waits, and never
  /// starts a run.
  void shareNow(int nights) {
    _share.press();
    try {
      sharer(shareText(nights)).then(_shared).catchError((Object _) => _shared(ShareOutcome.failed));
    } catch (_) {
      _shared(ShareOutcome.failed);
    }
  }

  void _shared(ShareOutcome outcome) {
    if (outcome == ShareOutcome.shared) return;
    _shareNote.set(outcome == ShareOutcome.copied ? 'Copied!' : 'Not shared');
    _noteLeft = _noteTime;
  }

  /// What the share button says right now.
  String get shareLabel => _noteLeft > 0 ? _shareNote.text : _shareWord.text;

  // ── The HUD ───────────────────────────────────────────────────────────────

  @override
  void hud(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (sim.phase == Phase.ready) return;
    // A soft veil from the top, so the yard shows through and the numbers
    // still read over a lit floor.
    final top = math.min(0.0, v.screen.top);
    if (top != _veilTop) {
      _veilTop = top;
      _veil.shader = veilShader(top);
    }
    canvas.drawRect(Rect.fromLTRB(v.screen.left, top, v.screen.right, _veilBottom), _veil);

    for (var i = 0; i < b.playerHearts; i++) {
      _drawHeart(canvas, v, i);
    }

    _fill.color = const Color(0x73060920);
    canvas.drawRRect(_nightPlate, _fill);
    _night.drawScaled(canvas, _cx, _hudRowY, 1 + 0.3 * _bump(_nightBump));

    // The score grows from its right edge, so it never leaves the screen.
    canvas.save();
    canvas.translate(b.worldWidth - 16, _hudRowY);
    canvas.scale(1 + 0.28 * _bump(_scoreBump));
    _score.draw(canvas, 0, 0, ax: 1);
    canvas.restore();

    _drawMeter(canvas, v);
    if (!_isPaused(v)) _drawWords(canvas, v);
  }

  /// A quick swell that dies away; [age] is seconds since it was set off.
  static double _bump(double age) => age < 0.6 ? math.exp(-7 * age) * math.cos(9 * age) : 0;

  void _drawHeart(Canvas canvas, SimView v, int i) {
    final sim = v.sim;
    final x = _heartX + i * _heartGap;
    const y = _hudRowY;
    if (i >= sim.hearts) {
      // An empty place where a heart was.
      drawIcon(canvas, heartPath, x, y, _heartSize - 1.5, const Color(0xFF232B61), outline: 2);
      final t = _heartLost[i];
      if (t < 0.1) {
        // It swells for an instant, then bursts into bits.
        drawIcon(canvas, heartPath, x, y, _heartSize * (1 + 5 * t), heartColor, outline: 2.5);
      } else if (t < 0.55) {
        final u = (t - 0.1) / 0.45;
        _fill.color = heartColor;
        for (var k = 0; k < 6; k++) {
          final a = k * math.pi / 3 + 0.4;
          final r = 9 + 26 * easeOut(u);
          canvas.drawCircle(Offset(x + math.cos(a) * r, y + math.sin(a) * r + 14 * u * u), 4.2 * (1 - u), _fill);
        }
      }
      return;
    }
    // Two quick thumps and a rest. The last heart beats faster.
    final rate = sim.hearts == 1 ? 1.9 : 1.05;
    final beat = (v.time * rate - i * 0.09) % 1.0;
    var swell = 0.0;
    if (beat < 0.14) {
      swell = 0.16 * math.sin(beat / 0.14 * math.pi);
    } else if (beat > 0.2 && beat < 0.34) {
      swell = 0.1 * math.sin((beat - 0.2) / 0.14 * math.pi);
    }
    final back = _heartBack[i];
    if (back < 0) return;
    if (back < 0.9) swell += 0.6 * spring(back);
    final size = _heartSize * (1 + swell);
    _fill.color = const Color(0x80060920);
    canvas.drawCircle(Offset(x, y + 4), size * 0.8, _fill);
    drawIcon(canvas, heartPath, x, y, size, heartColor, outline: 2.5);
    _fill.color = const Color(0xFFFFB3BD);
    canvas.drawOval(Rect.fromLTWH(x - size * 0.66, y - size * 0.7, size * 0.48, size * 0.36), _fill);
  }

  void _drawMeter(Canvas canvas, SimView v) {
    final sim = v.sim;
    final calm = v.settings.calm;
    final lit = _isLit(sim.phase);
    final near = !lit && _meterShown >= _nearlyFull;
    final thrill = near ? ((_meterShown - _nearlyFull) / (1 - _nearlyFull)).clamp(0.0, 1.0) : 0.0;
    final throb = near || lit ? 0.5 + 0.5 * math.sin(v.time * (calm ? 3 : 9 + 5 * thrill)) : 0.0;

    canvas.save();
    if (near && !calm) {
      // Nearly there: the whole meter swells with every throb.
      final s = 1 + 0.035 * throb * (0.4 + 0.6 * thrill);
      canvas.translate(_bar.center.dx, _bar.center.dy);
      canvas.scale(s, 1 + (s - 1) * 4);
      canvas.translate(-_bar.center.dx, -_bar.center.dy);
    }
    _fill.color = near || lit ? Color.lerp(inkBlue, deepYellow, 0.35 + 0.65 * throb)! : inkBlue;
    canvas.drawRRect(_meterEdge, _fill);
    _fill.color = const Color(0xFF10163F);
    canvas.drawRRect(_meterWell, _fill);

    final fillRight = _bar.left + 2.5 + (_bar.width - 5) * _meterShown;
    if (_meterShown > 0.004) {
      canvas.save();
      canvas.clipRRect(_meterInner);
      canvas.clipRect(Rect.fromLTRB(_bar.left, _bar.top, fillRight, _bar.bottom));
      _fill.color = near || lit ? Color.lerp(warmYellow, cream, 0.55 * throb)! : warmYellow;
      canvas.drawRect(_bar, _fill);
      _fill.color = deepYellow;
      canvas.drawRect(Rect.fromLTRB(_bar.left, _bar.bottom - 7, _bar.right, _bar.bottom), _fill);
      _fill.color = const Color(0x99FFF6C8);
      canvas.drawRect(Rect.fromLTRB(_bar.left, _bar.top + 4, _bar.right, _bar.top + 8), _fill);
      // Glints slide along the fill.
      _fill.color = const Color(0x8CFFFFFF);
      for (var k = 0; k < 2; k++) {
        final slide = ((v.time * 0.33 + k * 0.5) % 1.0) * (_bar.width + 60) - 40;
        canvas.save();
        canvas.translate(_bar.left + slide, 0);
        canvas.drawPath(_glint, _fill);
        canvas.restore();
      }
      // The bright leading edge.
      _fill.color = cream;
      canvas.drawRect(Rect.fromLTRB(fillRight - 3, _bar.top, fillRight, _bar.bottom), _fill);
      canvas.restore();
    }
    // Marks like the divisions on a real meter's window.
    _fill.color = const Color(0x33060920);
    for (var k = 1; k < 10; k++) {
      canvas.drawRect(Rect.fromLTWH(_bar.left + _bar.width * k / 10 - 1, _bar.top + 2.5, 2, _bar.height - 5), _fill);
    }

    // The units count: dark on the fill, light on the empty part.
    final pop = 1 + 0.22 * _bump(_unitsBump);
    final tx = _bar.center.dx + 10, ty = _bar.center.dy;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(_bar.left, _bar.top - 6, fillRight, _bar.bottom + 6));
    _unitsDark.drawScaled(canvas, tx, ty, pop);
    canvas.restore();
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(fillRight, _bar.top - 6, _bar.right, _bar.bottom + 6));
    _unitsLight.drawScaled(canvas, tx, ty, pop);
    canvas.restore();
    final boltX = tx - _unitsLight.width / 2 - 12;
    drawIcon(canvas, boltPath, boltX, ty, 8, boltX < fillRight ? const Color(0xFF3A2606) : warmYellow);

    if (_meterShown > 0.004 && _meterShown < 0.996) {
      // A spark rides the end of the fill. It shrinks to nothing while it
      // passes under the count, so the numbers can always be read.
      final clear = sparkClear(fillRight, boltX - 10, tx + _unitsLight.width / 2 + 2);
      final twinkle = (4 + 1.5 * math.sin(v.time * 12) + 4 * thrill) * clear;
      if (twinkle > 0.5) drawIcon(canvas, starPath, fillRight, ty, twinkle, cream, squashX: 0.8, turn: v.time * 2);
    }
    canvas.restore();
  }

  /// How much of the meter's spark shows (0 to 1) when it is at [x] and the
  /// units count covers [left] to [right]: none over the words, growing back
  /// over the [_sparkEase] units either side.
  static double sparkClear(double x, double left, double right) {
    final out = x < left ? left - x : (x > right ? x - right : 0.0);
    return out >= _sparkEase ? 1 : out / _sparkEase;
  }

  static const double _sparkEase = 14;

  // ── Words in play ─────────────────────────────────────────────────────────

  void _drawWords(Canvas canvas, SimView v) {
    final sim = v.sim;
    // The strip is y 114 to 150; the bar and its edge fill it exactly.
    const y = SimView.stripLineY + 2;
    if (sim.phase == Phase.wave || sim.phase == Phase.bright) {
      // The big UP NEPA! title belongs to the effects layer; this waits for it.
      final t = sim.phase == Phase.wave ? sim.phaseTime : b.waveTime + sim.phaseTime;
      if (t >= 2.6) {
        _stripLine(canvas, _breathe, y, popIn((t - 2.6) / 0.3), const Color(0xB3060920), const Color(0x00000000));
      }
      return;
    }
    // The boss's name and bar use the same place, so nothing is said while
    // it is here.
    if (!_stripFree(sim)) return;
    if (_bannerAge < _bannerTime) {
      final coming = popIn(_bannerAge / _bannerPop);
      final going = ((_bannerTime - _bannerAge) / _bannerPop).clamp(0.0, 1.0);
      final scale = math.min(coming, going);
      switch (_banner) {
        case _Banner.night:
          _stripLine(canvas, _bannerText, y, scale, const Color(0xF2131A47), warmYellow, pad: 64);
        case _Banner.boss:
          _stripLine(canvas, _bannerHot, y, scale, const Color(0xF23A1020), const Color(0xFFFF8A3D));
        case _Banner.overtime:
          _stripLine(canvas, _bannerHot, y, scale, const Color(0xF2131A47), const Color(0xFFFF8A3D));
      }
      return;
    }
    if (!v.settings.taught && !teaching.done && _teachShown == teaching.step) {
      _stripLine(canvas, _teach, y, popIn(_teachAge / 0.25), const Color(0xE6131A47), paleBlue);
    }
  }

  void _stripLine(Canvas canvas, Label label, double y, double scale, Color face, Color edge, {double pad = 40}) {
    if (scale <= 0.02) return;
    _stripPill.fit(_cx, y, label.width + pad, 30);
    canvas.save();
    canvas.translate(_cx, y);
    canvas.scale(scale);
    canvas.translate(-_cx, -y);
    _stripPill.draw(canvas, _fill, face, edge);
    label.draw(canvas, _cx, y);
    canvas.restore();
  }

  // ── Screens ───────────────────────────────────────────────────────────────

  @override
  void overlay(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (_isPaused(v)) {
      _fill.color = _sheet;
      canvas.drawRect(v.screen, _fill);
      if (!settingsOpen) _drawPause(canvas);
    } else if (sim.phase == Phase.ready) {
      _drawStart(canvas, v);
      if (settingsOpen) {
        _fill.color = _sheet;
        canvas.drawRect(v.screen, _fill);
      }
    } else if (sim.phase == Phase.gameOver) {
      _drawGameOver(canvas, v);
      if (settingsOpen) {
        _fill.color = _sheet;
        canvas.drawRect(v.screen, _fill);
      }
    }
    if (settingsOpen) _drawSettings(canvas);
  }

  /// Draw [button] at [scale] about its own middle.
  void _button(Canvas canvas, UiButton button, double scale) {
    if (scale == 1) {
      button.draw(canvas);
      return;
    }
    final c = button.rect.center;
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale);
    canvas.translate(-c.dx, -c.dy);
    button.draw(canvas);
  }

  /// A picture and a word side by side in the middle of [button].
  void _iconAndWord(Canvas canvas, UiButton button, Path icon, double size, Color color, Label word) {
    const gap = 14.0;
    final left = button.centreX - (size * 2 + gap + word.width) / 2;
    drawIcon(canvas, icon, left + size, button.centreY, size, color, outline: 0);
    word.draw(canvas, left + size * 2 + gap, button.centreY, ax: 0);
  }

  void _drawStart(Canvas canvas, SimView v) {
    final t = _readyTime;
    final s = v.settings;
    canvas.drawRect(v.screen, _startShade);
    _logo.draw(canvas, t, v.time, v.screen.top, calm: s.calm);
    if (TitleLogo.bulbLit(t, calm: s.calm)) _life.moths(canvas, _logo.bulbAtX, _logo.bulbAtY, v.time, 1);

    final words = popIn((t - TitleLogo.settled + 0.5) / 0.3);
    if (words > 0.02) _tagline.drawScaled(canvas, _cx, 408, words);

    if (s.best > 0) {
      if (s.best != _bestWritten || s.bestNights != _bestNightsWritten) {
        _bestWritten = s.best;
        _bestNightsWritten = s.bestNights;
        _bestWord.set('BEST ${s.best}');
        _bestNights.set(s.bestNights == 1 ? '1 NIGHT' : '${s.bestNights} NIGHTS');
      }
      // star, best, gap, moon, nights
      const icon = 26.0, gap = 22.0;
      final width = icon + _bestWord.width + gap + icon + _bestNights.width;
      var x = _cx - width / 2;
      const y = 462.0;
      _bestPill.fit(_cx, y, width + 44, 42);
      _bestPill.draw(canvas, _fill, const Color(0xD9131A47), const Color(0xFF34449A));
      drawIcon(canvas, starPath, x + 9, y, 11, warmYellow, turn: 0.15 * math.sin(v.time * 2));
      x += icon;
      _bestWord.draw(canvas, x, y, ax: 0);
      x += _bestWord.width + gap;
      drawIcon(canvas, moonPath, x + 9, y, 10, cream, turn: -0.5);
      x += icon;
      _bestNights.draw(canvas, x, y, ax: 0);
    }

    // The one big button. It breathes, so the eye goes to it.
    final breathe = s.calm ? 1.0 : 1 + 0.018 * math.sin(v.time * 3.2);
    canvas.save();
    _button(canvas, _play, popIn((t - 0.25) / 0.35) * breathe);
    _iconAndWord(canvas, _play, playPath, 21, const Color(0xFF2A1B05), _playWord);
    canvas.restore();

    if (onComputer) {
      _howTo.set('WASD or arrows to move. The mouse aims.');
      _howTo2.set('Click anywhere or press Space to play');
      _howTo.draw(canvas, _cx, 842);
      _howTo2.draw(canvas, _cx, 870);
    } else {
      _howTo.set('Drag to move. The torch aims itself.');
      _howTo.draw(canvas, _cx, 852);
    }
    _build.draw(canvas, _cx, b.worldHeight - 30);

    _gear.draw(canvas);
    drawIcon(canvas, gearPath, _gear.centreX, _gear.centreY, 18, cream, outline: 0);
  }

  void _drawPause(Canvas canvas) {
    _pauseCard.draw(canvas);
    _paused.draw(canvas, _cx, 322, 1);
    _carryOn.draw(canvas);
    _iconAndWord(canvas, _carryOn, playPath, 16, const Color(0xFF2A1B05), _carryWord);
    _pauseSettings.draw(canvas);
    _iconAndWord(canvas, _pauseSettings, gearPath, 15, cream, _settingsWord);
    if (onComputer) _pauseHint.draw(canvas, _cx, 638);
  }

  void _drawSettings(Canvas canvas) {
    _settingsCard.draw(canvas);
    _settingsTitle.draw(canvas, _cx, 216, 1);
    for (var i = 0; i < UiLayout.settingsRows; i++) {
      _fill.color = const Color(0xFF172057);
      canvas.drawRRect(_rowShapes[i], _fill);
      final row = UiLayout.settingsRow(i);
      _rowWords[i].draw(canvas, row.left + 20, row.center.dy, ax: 0);
      _switches[i].draw(canvas);
    }
    _done.draw(canvas);
    _doneWord.draw(canvas, _done.centreX, _done.centreY);
  }

  void _drawGameOver(Canvas canvas, SimView v) {
    final sim = v.sim;
    final t = sim.phaseTime;
    final calm = v.settings.calm;
    _fill.color = _sheet;
    canvas.drawRect(v.screen, _fill);

    // The headline drops in; the card follows.
    _overTitle.draw(canvas, _cx, 130, popIn(t / 0.3));
    final rise = popIn((t - 0.1) / 0.35);
    if (rise <= 0.02) return;
    final card = UiLayout.resultsCard;
    canvas.save();
    canvas.translate(_cx, card.center.dy);
    canvas.scale(0.6 + 0.4 * rise);
    canvas.translate(-_cx, -card.center.dy);
    _resultsCard.draw(canvas);

    final counted = ((t - _countDelay) / _countTime).clamp(0.0, 1.0);
    final shown = (sim.score * easeOut(counted)).round();
    if (shown != _countShown) {
      _countShown = shown;
      _bigScore.set('$shown');
    }
    final sinceCount = t - _countDelay - _countTime;
    const scoreY = 318.0;

    if (newBest && sinceCount > 0) {
      // A sunburst turns slowly behind a best score.
      canvas.save();
      canvas.clipRRect(_resultsClip);
      drawIcon(
        canvas,
        raysPath,
        _cx,
        scoreY,
        260 * popIn(sinceCount / 0.4),
        const Color(0x8C2A3984),
        turn: calm ? 0 : v.time * 0.25,
      );
      canvas.restore();
    }
    _scoreWord.draw(canvas, _cx, 232);
    // The number ticks while it counts, and lands with a bounce.
    final land = sinceCount > 0 && sinceCount < 0.8 ? 0.16 * spring(sinceCount) : 0.0;
    final fit = math.min(1.0, 380 / math.max(1.0, _bigScore.width));
    _bigScore.draw(canvas, _cx, scoreY, fit * (1 + land));

    if (newBest) {
      if (sinceCount > 0.1) {
        final stamp = sinceCount - 0.1;
        // The stamp comes down big and settles, a little crooked.
        final scale = stamp < 0.5 ? 1 + 1.4 * math.exp(-11 * stamp) * math.cos(6 * stamp) : 1.0;
        canvas.save();
        canvas.translate(_cx, 404);
        canvas.rotate(-0.06);
        canvas.scale(scale);
        _fill.color = inkBlue;
        canvas.drawRRect(_stampEdge, _fill);
        _fill.color = const Color(0xFFB8324A);
        canvas.drawRRect(_stamp.shift(const Offset(0, 5)), _fill);
        _fill.color = heartColor;
        canvas.drawRRect(_stamp, _fill);
        _newBest.draw(canvas, 0, 0);
        canvas.restore();
        for (var k = 0; k < 6; k++) {
          // Stars twinkle round the number.
          final size = 9.0 * math.max(0.0, math.sin(v.time * 3.1 + k * 1.9)) * math.min(1.0, stamp * 3);
          if (size < 1) continue;
          drawIcon(canvas, starPath, _cx + _starX[k], scoreY + _starY[k], size, cream, turn: v.time + k);
        }
      }
    } else {
      _bestLine.draw(canvas, _cx, 402);
    }

    _fill.color = const Color(0xFF34449A);
    canvas.drawRect(const Rect.fromLTWH(110, 446, 320, 3), _fill);
    final nights = sim.nightsSurvived;
    // One moon for every night lived through (as many as fit).
    final moons = math.min(nights, 8);
    for (var k = 0; k < moons; k++) {
      final appear = popIn((t - 0.7 - k * 0.09) / 0.25);
      if (appear <= 0.02) continue;
      final x = _cx + (k - (moons - 1) / 2) * 32;
      drawIcon(canvas, moonPath, x, 484, 11 * appear, cream, outline: 2, turn: -0.5);
    }
    _survived.draw(canvas, _cx, moons > 0 ? 528 : 500);
    _cheer.draw(canvas, _cx, moons > 0 ? 568 : 548);
    canvas.restore();

    // The buttons arrive when they can be pressed.
    final ready = popIn((t - b.gameOverLock) / 0.3);
    if (ready <= 0.02) return;
    canvas.save();
    _button(canvas, _again, ready * (calm ? 1 : 1 + 0.015 * math.sin(v.time * 3.2)));
    _iconAndWord(canvas, _again, playPath, 16, const Color(0xFF2A1B05), _againWord);
    canvas.restore();
    canvas.save();
    _button(canvas, _share, ready);
    if (_noteLeft > 0) {
      _shareNote.draw(canvas, _share.centreX, _share.centreY);
    } else {
      _shareIcon(canvas, _share.centreX - _shareWord.width / 2 - 14, _share.centreY);
      _shareWord.draw(canvas, _share.centreX + 16, _share.centreY);
    }
    canvas.restore();
    canvas.save();
    _button(canvas, _overGear, ready);
    drawIcon(canvas, gearPath, _overGear.centreX, _overGear.centreY, 19, cream, outline: 0);
    canvas.restore();
  }

  /// Three dots joined by two lines: the usual sign for sharing.
  void _shareIcon(Canvas canvas, double x, double y) {
    _line
      ..color = cream
      ..strokeWidth = 3.5;
    canvas.drawLine(Offset(x - 9, y), Offset(x + 8, y - 10), _line);
    canvas.drawLine(Offset(x - 9, y), Offset(x + 8, y + 10), _line);
    _fill.color = cream;
    canvas.drawCircle(Offset(x - 9, y), 6, _fill);
    canvas.drawCircle(Offset(x + 8, y - 10), 5.5, _fill);
    canvas.drawCircle(Offset(x + 8, y + 10), 5.5, _fill);
  }
}
