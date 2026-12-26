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

// ── The interface's own colours ─────────────────────────────────────────────
/// Outlines and drop shadows: nearly black, with a little blue in it.
const Color inkBlue = Color(0xFF060920);

/// Panels and blue buttons, from the face down to the underside.
const Color panelBlue = Color(0xFF1E2A66);
const Color panelLight = Color(0xFF2E3D8C);
const Color panelDeep = Color(0xFF131A47);

/// The underside of a yellow button, and the hot end of the meter.
const Color deepYellow = Color(0xFFE08A1E);

/// The lightest warm tone: highlights, the lit bulb.
const Color cream = Color(0xFFFFF6C8);

/// The game's own lettering (Lilita One, bundled; see the README).
const String gameFont = 'Lilita';

/// A hard little drop shadow, so words read over the lit floor as well as
/// over the dark. No blur: it is an offset copy of the letters.
const List<Shadow> hardShadow = [Shadow(color: Color(0xCC060920), offset: Offset(0, 2))];

/// Lettering in the game's family at any size.
TextStyle lettering(double size, Color color, {bool shadow = true, double spacing = 0}) => TextStyle(
  fontFamily: gameFont,
  color: color,
  fontSize: size,
  letterSpacing: spacing,
  shadows: shadow ? hardShadow : null,
);

final TextPaint hudText = TextPaint(style: lettering(24, const Color(0xFFFFFFFF)));
final TextPaint smallText = TextPaint(style: lettering(21, paleBlue));
final TextPaint titleText = TextPaint(style: lettering(84, warmYellow, spacing: 2));
final TextPaint bigText = TextPaint(style: lettering(46, const Color(0xFFFFFFFF)));

/// For a headline too long for [bigText].
final TextPaint wideText = TextPaint(style: lettering(38, const Color(0xFFFFFFFF)));
