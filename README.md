# UP NEPA!

An arcade shooter for web and Android. The power has gone out in a Nigerian compound, creatures made of darkness are coming over the fence, and your torch is your weapon. Fill the prepaid meter and the light comes back: **UP NEPA!**

- **Play on the web:** https://nasredeenabdulhaleem.github.io/up-nepa/
- **Android APK:** https://github.com/nasredeenabdulhaleem/up-nepa/releases/latest

## Status

| Phase | What | State |
|---|---|---|
| 1 | Pipeline: empty game on GitHub Pages, signed APK | done |
| 2 | Light test: player, torch, darkness | done |
| 3 | Fun test: Shades, units, meter, UP NEPA!, hearts, restart | done, **waiting for feedback** |
| 4 | Full game: all enemies, upgrades, battery, generator, boss | next |
| 5 | Look and sound | |
| 6 | Finish: balance, performance, sharing, link preview | |

## Controls

| | Move | Aim |
|---|---|---|
| Phone, one thumb | Drag anywhere | Automatic: the torch turns to the nearest enemy |
| Phone, two thumbs | First thumb down | A second thumb takes over the aim while it is held |
| Computer | WASD or arrow keys | Mouse |

Escape or P pauses on a computer. Leaving the tab or the app pauses too.

## How it is built

One Flutter codebase using the [Flame](https://flame-engine.org) engine. Nobody needs Flutter or Android Studio installed: GitHub Actions builds everything.

| Workflow | When it runs | What it does |
|---|---|---|
| `check` | Every push that changes code | `flutter analyze` and `flutter test` |
| `deploy-web` | Push to `main` that changes code or assets | Same checks, builds the web version, publishes to GitHub Pages |
| `release-apk` | By hand only: Actions > release-apk > Run workflow | Same checks, builds one signed APK for arm and arm64, attaches it to a GitHub Release |

All three run on Linux, cache Flutter, cancel older runs on the same branch, and stop after 20 minutes. The Flutter version is pinned to 3.50.1 in each workflow file (`FLUTTER_VERSION`).

## Tuning the game

Every balance number lives in [lib/game/balance.dart](lib/game/balance.dart). Change it there, push to `main`, and the web version updates in a few minutes.

## Code layout

| Path | What |
|---|---|
| [lib/game/balance.dart](lib/game/balance.dart) | Every tunable number |
| [lib/rules/sim.dart](lib/rules/sim.dart) | The rules, in plain Dart with no drawing. Enemies, bolts and units come from fixed-size pools |
| [lib/rules/bot.dart](lib/rules/bot.dart) | The automatic test player |
| [lib/game/up_nepa_game.dart](lib/game/up_nepa_game.dart) | Game loop and controls |
| [lib/game/sim_view.dart](lib/game/sim_view.dart) | All drawing |
| [test/sim_test.dart](test/sim_test.dart) | Tests for the rules, plus 200 bot runs |

The test player prints its result in every `flutter test` run. On the phase 3 build it reaches night 4 on average, in runs of about two and a half minutes, and no run is endless. It plays worse than a person (it lets itself be cornered), so treat it as a floor.

## Android signing

Release APKs are signed with a keystore made for this game. It is **not** in this repo. The `release-apk` workflow reads it from three GitHub Secrets:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The keystore file, base64 encoded |
| `ANDROID_KEYSTORE_PASSWORD` | The keystore password (the key uses the same one) |
| `ANDROID_KEY_ALIAS` | `upnepa` |

If any secret is missing, the workflow stops with a clear error. It never falls back to a debug key, and it checks the finished APK's certificate before releasing.

**Back up the keystore and its password.** Android only installs an update over an existing app when both are signed with the same key. If the keystore is lost, everyone has to uninstall and reinstall, and loses their best score. Keep a copy of the keystore file and the password in a password manager or other safe place away from this computer.

To add or replace the secrets (needs the [GitHub CLI](https://cli.github.com), run from the folder holding the keystore):

```sh
base64 -i up-nepa-upload.p12 | gh secret set ANDROID_KEYSTORE_BASE64 --repo nasredeenabdulhaleem/up-nepa
gh secret set ANDROID_KEYSTORE_PASSWORD --repo nasredeenabdulhaleem/up-nepa < password.txt
gh secret set ANDROID_KEY_ALIAS --repo nasredeenabdulhaleem/up-nepa --body upnepa
```

Or paste the same three values in the browser under Settings > Secrets and variables > Actions > New repository secret.

To make a brand new keystore (only if the old one is lost):

```sh
openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c 32 > password.txt
openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 10950 -subj "/CN=UP NEPA"
openssl pkcs12 -export -inkey key.pem -in cert.pem -name upnepa -out up-nepa-upload.p12 -passout file:password.txt
rm key.pem cert.pem
```

## Decisions

Recorded here so they can be questioned later.

- **Play area is fixed at 540 x 960 world units, portrait.** Every device sees exactly this area, scaled to fit, so scores are comparable.
- **Darkness is one offscreen layer**: a dark sheet with soft holes cut out for the torch beam, the glow around the player and the small lights. No blurs, and only one full-screen layer. Enemies are drawn under the sheet and their eyes on top of it, so anything outside the light shows as a pair of eyes.
- **The torch fires light bolts** at the nearest enemy inside the beam. Aiming decides what gets hit; the player never presses a fire button.
- **The rules run at a fixed 120 steps per second**, separate from the frame rate, so the game plays the same on a 60 Hz phone and a 144 Hz monitor.
- **Two-thumb aim is by order, not by side of the screen**: the first finger down moves, a second finger aims. It works the same for left-handed players.
- **After UP NEPA!, leftover units still give score** but do not count towards the next night's meter.
- **`AUTOPLAY` and `WARP` build flags** let the test bot play and skip ahead. They exist so screenshots can be taken without a person, and are off in every published build.
- **No Material or Cupertino widgets.** The app starts straight into the Flame game, with no stock Flutter styling and no icon fonts to download.
- **Web renderer is bundled with the game** (`--no-web-resources-cdn`) instead of loaded from Google's CDN. The page makes no third-party requests.
- **Web build is JavaScript plus CanvasKit, not WebAssembly Dart.** It is the build that behaves the same in Chrome, Safari, Firefox and Edge today.
- **Android application id is `com.upnepa.up_nepa`.** It cannot change once people have installed the app without them reinstalling.
- **The keystore is PKCS12 and was made with OpenSSL**, because Java is not installed on the development machine. Gradle reads it the same way as one made with `keytool`.
- **The build label** (`web.12`, `apk.3`) is shown at the bottom of the screen so you can tell which build you are looking at.
- **`check` and `deploy-web` both run on a push to `main`.** The checks run twice there; that keeps `deploy-web` safe on its own and costs about two minutes of free runner time.

## Download size

Measured on the phase 1 build, gzip-compressed as browsers receive it:

| | Size |
|---|---|
| Game code (`main.dart.js`) | 0.4 MB |
| Renderer in Chrome and Edge | 2.1 MB |
| Renderer in Safari and Firefox | 2.9 MB |

So the first visit downloads about 2.5 MB in Chrome and 3.3 MB in Safari. Almost all of it is Flutter's renderer, which is cached after the first visit. The `deploy-web` run summary reports the current numbers on every deploy.

## Credits and licences

- [Flutter](https://flutter.dev), BSD 3-Clause
- [Flame](https://flame-engine.org), MIT
- Text currently uses the Roboto font that ships with Flutter (Apache 2.0)

No third-party art or audio is used yet. Sources will be listed here as they are added.
