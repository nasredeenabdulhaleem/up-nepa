import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import 'audio_backend.dart';
import 'players_backend.dart' show buzzPhone;
import 'sound_bank.dart';
import 'test_mode.dart';

// The few pieces of the browser's Web Audio engine that are used here.

@JS('AudioContext')
external JSAny? get _contextClass;

@JS('AudioContext')
extension type _Context._(JSObject _) implements JSObject {
  external _Context([JSObject options]);
  external double get currentTime;
  external String get state;
  external JSObject get destination;
  external JSPromise<JSAny?> resume();
  external JSPromise<JSAny?> suspend();
  external _Gain createGain();
  external _Squash createDynamicsCompressor();
  external _Source createBufferSource();
  external _Meter createAnalyser();
  external double get sampleRate;
  external JSPromise<_Buffer> decodeAudioData(JSArrayBuffer data);
}

extension type _Meter._(JSObject _) implements _Node {
  external void getFloatTimeDomainData(JSFloat32Array into);
}

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({double sampleRate});
}

extension type _Param._(JSObject _) implements JSObject {
  external set value(double v);
  external void setTargetAtTime(double target, double startTime, double timeConstant);
}

extension type _Node._(JSObject _) implements JSObject {
  external void connect(JSObject to);
  external void disconnect();
}

extension type _Gain._(JSObject _) implements _Node {
  external _Param get gain;
}

extension type _Squash._(JSObject _) implements _Node {
  external _Param get threshold;
  external _Param get knee;
  external _Param get ratio;
  external _Param get attack;
  external _Param get release;
}

extension type _Buffer._(JSObject _) implements JSObject {
  external double get duration;
}

extension type _Source._(JSObject _) implements _Node {
  external set buffer(_Buffer b);
  external set loop(bool v);
  external set loopStart(double v);
  external set loopEnd(double v);
  external _Param get playbackRate;
  external void start([double when, double offset]);
  external void stop([double when]);
}

/// Sound in a browser, straight through its Web Audio engine.
///
/// Every file is decoded once into memory. A short sound is then a
/// throw-away "source" that plays the shared data, at any pitch, with almost
/// no delay. A loop is a source told to go round: the engine repeats it to
/// the exact sample, so there is no gap, and loops started at the same
/// instant stay in step for ever.
class WebAudioBackend extends AudioBackend {
  static bool get supported => !_contextClass.isUndefinedOrNull;

  _Context? _ctx;
  _Gain? _shotBus;
  _Node? _out;

  final Map<String, _Buffer> _buffers = {};
  final List<_Gain?> _gain = List.filled(Loop.values.length, null);
  final List<_Source?> _source = List.filled(Loop.values.length, null);
  final List<bool> _on = List.filled(Loop.values.length, false);

  /// Where in the loop to carry on from, in seconds.
  final List<double> _offset = List.filled(Loop.values.length, 0);

  /// The engine's clock at the (possibly imagined) moment the loop was at 0.
  final List<double> _origin = List.filled(Loop.values.length, 0);

  bool _unlocked = false, _hidden = false;

  @override
  Future<void> load() async {
    try {
      _Context ctx;
      try {
        // The music is made at 32000 samples a second; an engine running at
        // the same speed plays it untouched.
        ctx = _Context(_Options(sampleRate: 32000));
      } catch (_) {
        ctx = _Context();
      }
      // A gentle limiter on the way out, so a pile-up of loud moments is
      // squeezed instead of crackling.
      final squash = ctx.createDynamicsCompressor();
      squash.threshold.value = -9;
      squash.knee.value = 8;
      squash.ratio.value = 8;
      squash.attack.value = 0.003;
      squash.release.value = 0.2;
      squash.connect(ctx.destination);
      _out = squash;
      for (final l in Loop.values) {
        final g = ctx.createGain();
        g.gain.value = 0;
        g.connect(squash);
        _gain[l.index] = g;
      }
      _shotBus = ctx.createGain()..connect(squash);
      _ctx = ctx;
      if (audioTest) {
        final meter = ctx.createAnalyser();
        squash.connect(meter);
        _meter = meter;
      }
      if (_unlocked) _wake();
    } catch (_) {
      _ctx = null;
      return;
    }
    // What is heard first is fetched first.
    final files = <String>[
      for (final l in Loop.night) l.file,
      Loop.crickets.file,
      for (final s in Sfx.values) ...s.files,
      for (final l in Loop.values) l.file,
    ];
    for (final file in files) {
      if (_buffers.containsKey(file)) continue;
      await _fetch(file);
      _settle();
    }
    if (audioTest) {
      final lengths = [for (final e in _buffers.entries) '${e.key} ${e.value.duration.toStringAsFixed(4)}'];
      // ignore: avoid_print
      print('AUDIO loaded ${_buffers.length} of ${files.toSet().length} at ${_ctx?.sampleRate} Hz: $lengths');
    }
  }

  _Meter? _meter;
  final Float32List _heard = Float32List(2048);

  /// For automated checks only (see [audioTest]): what is coming out now.
  @override
  String probe() {
    final ctx = _ctx, meter = _meter;
    if (ctx == null || meter == null) return 'no engine';
    try {
      final data = _heard.toJS;
      meter.getFloatTimeDomainData(data);
      final heard = data.toDart;
      var sum = 0.0, peak = 0.0;
      for (final v in heard) {
        sum += v * v;
        if (v.abs() > peak) peak = v.abs();
      }
      final rms = sum / heard.length;
      final loops = [for (final l in Loop.values) if (_source[l.index] != null) l.name];
      return '${ctx.state} t=${ctx.currentTime.toStringAsFixed(2)} power=${rms.toStringAsExponential(2)} '
          'peak=${peak.toStringAsFixed(3)} loops=$loops';
    } catch (e) {
      return 'probe failed: $e';
    }
  }

  Future<void> _fetch(String file) async {
    final ctx = _ctx;
    if (ctx == null) return;
    try {
      final data = await rootBundle.load('$audioFolder$file');
      // The engine takes the bytes away for good, so give it a copy.
      final bytes = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      _buffers[file] = await ctx.decodeAudioData(bytes.buffer.toJS).toDart;
    } catch (_) {
      // A sound that cannot be loaded is simply never heard.
    }
  }

  void _wake() {
    try {
      final ctx = _ctx;
      if (ctx != null && ctx.state != 'running') ctx.resume().toDart.catchError((Object _) => null);
    } catch (_) {}
  }

  @override
  void unlock() {
    _unlocked = true;
    _wake();
  }

  @override
  void hidden(bool hidden) {
    _hidden = hidden;
    try {
      if (hidden) {
        // Freezes everything on the spot, mid-sound.
        _ctx?.suspend().toDart.catchError((Object _) => null);
      } else if (_unlocked) {
        _wake();
      }
    } catch (_) {}
  }

  @override
  void play(Sfx sound, int file, double volume, double rate) {
    final ctx = _ctx, bus = _shotBus, buffer = _buffers[sound.files[file]];
    if (ctx == null || bus == null || buffer == null || !_unlocked || _hidden) return;
    try {
      if (ctx.state != 'running') {
        // A browser may put the engine to sleep (a phone call, a long idle).
        _wake();
        return;
      }
      final source = ctx.createBufferSource();
      source.buffer = buffer;
      source.playbackRate.value = rate;
      final gain = ctx.createGain();
      gain.gain.value = volume;
      source.connect(gain);
      gain.connect(bus);
      source.start();
    } catch (_) {}
  }

  @override
  void stopShots() {
    final ctx = _ctx, out = _out;
    if (ctx == null || out == null) return;
    try {
      // Unplug everything that is ringing, and plug in a fresh, empty lead.
      _shotBus?.disconnect();
      _shotBus = ctx.createGain()..connect(out);
    } catch (_) {}
  }

  @override
  void run(List<Loop> loops, {required bool on, bool restart = false}) {
    final ctx = _ctx;
    var now = 0.0;
    try {
      // Read the clock once, so loops stopped together agree on where they are.
      now = ctx?.currentTime ?? 0;
    } catch (_) {}
    for (final l in loops) {
      final i = l.index;
      if (on) {
        if (restart) {
          _offset[i] = 0;
          _stop(l);
        }
        _on[i] = true;
      } else {
        if (_on[i] && _source[i] != null && ctx != null) {
          // Remember where it was, to carry on from there.
          _offset[i] = (now - _origin[i]) % l.seconds;
        }
        _on[i] = false;
        _stop(l);
      }
    }
    if (on) _settle();
  }

  void _stop(Loop l) {
    try {
      _source[l.index]?.stop();
      _source[l.index]?.disconnect();
    } catch (_) {}
    _source[l.index] = null;
  }

  /// Start every loop that should be running and is not. The night layers
  /// wait for each other, then start on the same instant.
  void _settle() {
    final ctx = _ctx;
    if (ctx == null) return;
    try {
      if (_unlocked && !_hidden && ctx.state != 'running') _wake();
      final when = ctx.currentTime + 0.03;
      final nightReady = Loop.night.every((l) => _buffers.containsKey(l.file));
      for (final l in Loop.values) {
        final i = l.index;
        final buffer = _buffers[l.file];
        if (!_on[i] || _source[i] != null || buffer == null) continue;
        if (Loop.night.contains(l) && !nightReady) continue;
        // If the browser did not skip the padding at the ends of the MP3,
        // the decoded sound is longer than the loop: go round the right part.
        final extra = buffer.duration - l.seconds;
        final skip = extra > 0.002 ? (extra < 0.0345 ? extra : 0.0345) : 0.0;
        final source = ctx.createBufferSource();
        source.buffer = buffer;
        source.loop = true;
        source.loopStart = skip;
        source.loopEnd = skip + (l.seconds < buffer.duration ? l.seconds : buffer.duration);
        source.connect(_gain[i]!);
        final offset = _offset[i] % l.seconds;
        source.start(when, skip + offset);
        _origin[i] = when - offset;
        _source[i] = source;
      }
    } catch (_) {}
  }

  @override
  void volume(Loop loop, double volume) {
    final ctx = _ctx;
    if (ctx == null) return;
    try {
      // A very short glide instead of a step: a step in loudness clicks.
      _gain[loop.index]?.gain.setTargetAtTime(volume, ctx.currentTime, 0.02);
    } catch (_) {}
  }

  @override
  void buzz(Buzz kind) => buzzPhone(kind);
}
