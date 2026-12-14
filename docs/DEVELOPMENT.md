# Developing EE2 OCR

The [Swift package](../Package.swift) has two targets for macOS 14 and later. **PoECore** turns a screenshot
into item text. **PoEPriceCheck** owns the menu bar, shortcuts, screen capture, clipboard and floating EE2 window.
The package uses system frameworks and has no external Swift dependencies.

## Get a working copy

The wrapper lives on `ee2-ocr`. If you have `EE2-OCR.bundle`, run these commands from its directory.

```sh
git clone --branch ee2-ocr EE2-OCR.bundle EE2-OCR
cd EE2-OCR
git status --short --branch
```

The bundle contains Git history. Its clone uses the local bundle file as `origin`. To build without Git,
extract `EE2-OCR-source.zip` and enter the `EE2-OCR` directory. For installation, permissions and running the
menu bar app, see the [README](../README.md).

## Trace an item check

| Stage | Code | Behavior |
| --- | --- | --- |
| Startup | [main.swift](../Sources/PoEPriceCheck/main.swift), [KeyTap.swift](../Sources/PoEPriceCheck/KeyTap.swift) | Load the dictionary, install the status menu and keyboard event tap, and warm up Vision. The tap ignores auto-repeat and matches exact modifiers. |
| Capture | [GameSession.swift](../Sources/PoEPriceCheck/GameSession.swift) | Save the frontmost stream window, screen and cursor at key-down. ScreenCaptureKit captures the full display under the pointer, excluding this app. Stash tooltips can be far from the item. |
| Recognition | [TooltipReader.swift](../Sources/PoECore/TooltipReader.swift), [ItemParser.swift](../Sources/PoECore/ItemParser.swift), [GameData.swift](../Sources/PoECore/GameData.swift) | Find aligned Vision text lines, use tooltip colors and layout to infer item fields, and match names and modifiers against the dictionary. |
| Output | [ItemText.swift](../Sources/PoECore/ItemText.swift) | Reject unrecognized items. Format plain text for the clipboard or advanced text with modifier headers for EE2. OCR cannot reliably infer every prefix, suffix or tier. |
| Coordination | [ItemCheck.swift](../Sources/PoEPriceCheck/ItemCheck.swift), [Toast.swift](../Sources/PoEPriceCheck/Toast.swift) | Show progress immediately and load EE2 alongside OCR for Control+D. Retry an unrecognized frame once, at least 300 ms after the first attempt began. A newer request or Esc cancels pending work. |
| Display | [EE2Window.swift](../Sources/PoEPriceCheck/EE2Window.swift) | Host EE2 in a nonactivating AppKit panel on the side opposite the cursor. Reuse an open panel for the next check. Close it when the stream loses focus or EE2 exits. |

### When EE2 changes

The wrapper uses the **Open in Browser** client supplied by the running EE2 app. The integration depends on
three details that can change between versions.

1. Find the process with bundle ID `com.electron.exiled-exchange-2`. Use `lsof` scoped to its PID and require
   exactly one TCP listener on `127.0.0.1`. The port can change when EE2 restarts.
2. Load `http://127.0.0.1:<port>/index.html` in a nonpersistent `WKWebView`. Once the client is ready,
   pass item text as a WebKit argument to `callAsyncJavaScript`, set the value of
   `#overlay-window textarea[placeholder][rows="1"]` and dispatch a bubbling `input` event.
3. Read the width of `#price-window` to size the native panel. A mutation observer reports when EE2 closes
   its price window. Dismissing the native panel releases the web view and its connection.

If copying works but the panel fails, check EE2's local client and these selectors first. Use the live test
below after updating EE2 or changing the advanced item format.

## Run tests

From the repository root, run the offline suite.

```sh
swift test -c release
```

It covers shortcut matching, eligible window titles, synthetic tooltips, real screenshots, parsing and both
text formats. The EE2 test is skipped by default. To run just that test, start EE2 in English on a Mac
with a graphical session, then run

```sh
POE_EE2_LIVE=1 swift test -c release --filter EE2WindowTests
```

The [integration test](../Tests/PoEPriceCheckTests/EE2WindowTests.swift) briefly displays the real EE2 panel.
It checks a ring and then gloves, the panel's fullscreen settings, clipboard preservation and dismissal after
simulated focus loss. Avoid changing the clipboard during the test. Run `POE_EE2_LIVE=1 swift test -c release`
for both suites together.

For a manual check, follow [Run and check an item](../README.md#run-and-check-an-item) in a fullscreen stream.
Verify that moving the pointer leaves the panel open, switching away dismisses it, and pressing Control+D
in the GeForce NOW launcher does nothing. These checks cover keyboard permissions and macOS Spaces.

### Add a screenshot case

Place `<name>.jpg` and `<name>.expected.json` in [Fixtures/screens](../Fixtures/screens).
Remove private information from the image first. Copy [the ring example](../Fixtures/screens/rare_ring.expected.json)
to assert specific modifier lines with `itemLines`. For two competing tooltips, include `cursor` as `[x, y]`
in image pixels measured from the top left, as in [the stash example](../Fixtures/screens/stash_currency_chaos.expected.json).
The [fixture test](../Tests/PoECoreTests/OCRTests.swift) discovers every expected JSON file automatically.

```sh
swift test -c release --filter FixtureOCRTests
```

## Build and update the dictionary

The [installer](../scripts/build_app.sh) uses [Data/poe2.json](../Data/poe2.json) for normal builds.
It stages and verifies the signed app before replacing the installed copy. Machine-specific overrides for
`SCRATCH`, `APP` and `BUNDLE_ID` can go in `scripts/local.env`. The installer sources this ignored file as
shell code. Use only settings you trust. Changing `APP` still stops running processes named `PoEPriceCheck`.

After a game update, use the following command only when you want to **replace the dictionary and reinstall the app**.
It needs network access, `curl` and Python 3.

```sh
./scripts/build_app.sh --refresh-data
swift test -c release
git diff --stat -- Data/poe2.json
```

The installer downloads PoE 2 trade items and stats plus [RePoE](https://github.com/repoe-fork/repoe-fork)
base types into `.cache/`. [ocr_data.py](../tools/ocr_data.py) builds the compact vocabulary from those files.
Review the dictionary changes and include the generated JSON in the commit so normal installations stay offline.

## Package a committed version

Run on `ee2-ocr` with a clean working tree. Both files include only committed content. The ZIP contains the
current source tree and the bundle also preserves history.

```sh
mkdir -p build
git archive --format=zip --prefix=EE2-OCR/ --output=build/EE2-OCR-source.zip HEAD
git bundle create build/EE2-OCR.bundle HEAD refs/heads/ee2-ocr
git bundle verify build/EE2-OCR.bundle
unzip -tq build/EE2-OCR-source.zip
```
