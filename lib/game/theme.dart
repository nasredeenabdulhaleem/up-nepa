import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

/// Colours and lettering shared by every part of the drawing.

const Color nightBlue = Color(0xFF0B1030);
const Color floorColor = Color(0xFF3B4474);
const Color floorLine = Color(0xFF4A548A);
const Color wallColor = Color(0xFF8A6A4A);
const Color warmYellow = Color(0xFFFFD45A);
const Color shadeColor = Color(0xFF1A1033);
const Color shadeEdge = Color(0xFF7B4DFF);
const Color heartColor = Color(0xFFFF5A6E);
const Color paleBlue = Color(0xFFB8C0FF);

/// The game's own lettering (Lilita One, bundled; see the README).
const String gameFont = 'Lilita';

final TextPaint hudText = TextPaint(
  style: const TextStyle(fontFamily: gameFont, color: Color(0xFFFFFFFF), fontSize: 24),
);
final TextPaint smallText = TextPaint(
  style: const TextStyle(fontFamily: gameFont, color: paleBlue, fontSize: 21),
);
final TextPaint titleText = TextPaint(
  style: const TextStyle(fontFamily: gameFont, color: warmYellow, fontSize: 84, letterSpacing: 2),
);
final TextPaint bigText = TextPaint(
  style: const TextStyle(fontFamily: gameFont, color: Color(0xFFFFFFFF), fontSize: 46),
);

/// For a headline too long for [bigText].
final TextPaint wideText = TextPaint(
  style: const TextStyle(fontFamily: gameFont, color: Color(0xFFFFFFFF), fontSize: 38),
);
