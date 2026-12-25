import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

/// True on a computer, where the player has a keyboard and a mouse. On the
/// web this follows the machine the browser runs on. Words on the screen use
/// it to say "click" and name keys instead of "tap"; nothing else depends on
/// it, and every control works everywhere.
bool get onComputer =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.linux;
