import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Where the game lives.
const String shareLink = 'https://nasredeenabdulhaleem.github.io/up-nepa/';

/// The words a player sends to a friend after a run that lasted [nights]
/// whole nights.
String shareText(int nights) {
  if (nights <= 0) return 'The dark got me on night 1. Beat me: $shareLink';
  final word = nights == 1 ? 'night' : 'nights';
  return 'I survived $nights $word without light. Beat me: $shareLink';
}

/// The line on the results screen.
String survivedLine(int nights) {
  if (nights <= 0) return 'Lost on the first night';
  return nights == 1 ? 'Survived 1 night' : 'Survived $nights nights';
}

enum ShareOutcome { shared, copied, failed }

typedef TextSender = Future<void> Function(String text);

/// Offer [text] to the device's share sheet. If there is none, or it fails,
/// put the text on the clipboard instead. Never throws.
Future<ShareOutcome> shareOrCopy(String text, {TextSender share = _deviceShare, TextSender copy = _deviceCopy}) async {
  try {
    await share(text);
    return ShareOutcome.shared;
  } catch (_) {
    // Fall through to the clipboard.
  }
  try {
    await copy(text);
    return ShareOutcome.copied;
  } catch (_) {
    return ShareOutcome.failed;
  }
}

Future<void> _deviceShare(String text) async {
  // Without the share sheet, a browser would otherwise open a new e-mail;
  // copying is kinder.
  await SharePlus.instance.share(ShareParams(text: text, mailToFallbackEnabled: false));
}

Future<void> _deviceCopy(String text) => Clipboard.setData(ClipboardData(text: text));
