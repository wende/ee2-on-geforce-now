# Developing EE2 on GeForce NOW

The [Swift package](../Package.swift) has two production targets for macOS 14 and later. **PoECore** turns a screenshot
into item text. **EE2OnGeForceNOW** owns the menu bar, shortcuts, screen capture, clipboard and floating EE2 window.
The package uses system frameworks and has no external Swift dependencies.

## Get a working copy

The wrapper lives on `main`. If you have `EE2-OCR.bundle`, run these commands from its directory.

```sh
git clone --branch main EE2-OCR.bundle EE2-OCR
cd EE2-OCR
git status --short --branch
```

The bundle contains Git history. Its clone uses the local bundle file as `origin`. To build without Git,
extract `EE2-OCR-source.zip` and enter the `EE2-OCR` directory. For installation, permissions and running the
menu bar app, see the [README](../README.md).

### Upgrading a locally patched clone

The annotated session tap fix is on `main` and the executable target has moved. If you applied the fix by
hand to 0.1, first inspect your changes.

```sh
git status --short --branch
git diff HEAD -- Sources/PoEPriceCheck/KeyTap.swift
```

If you're on `main` and the only change is the event tap location, save it in a stash before pulling.

```sh
git stash push -m "Local 0.1 shortcut fix" -- Sources/PoEPriceCheck/KeyTap.swift
git pull --ff-only
./scripts/build_app.sh
open "$HOME/Applications/EE2 on GeForce NOW.app"
```

Leave that stash unapplied. The fix is already in [KeyTap.swift](../Sources/EE2OnGeForceNOW/KeyTap.swift).
For other local edits, review and preserve them separately before updating.

## Trace an item check

| Stage | Code | Behavior |
| --- | --- | --- |
| Startup | [main.swift](../Sources/EE2OnGeForceNOW/main.swift), [KeyTap.swift](../Sources/EE2OnGeForceNOW/KeyTap.swift) | Load the dictionary, install the status menu and keyboard event tap, and warm up Vision. The tap ignores auto-repeat and matches exact modifiers. |
| Capture | [GameSession.swift](../Sources/EE2OnGeForceNOW/GameSession.swift) | Save the frontmost stream window, screen and cursor at key-down. ScreenCaptureKit captures the full display under the pointer, excluding this app. Stash tooltips can be far from the item. |
| Recognition | [TooltipReader.swift](../Sources/PoECore/TooltipReader.swift), [ItemParser.swift](../Sources/PoECore/ItemParser.swift), [GameData.swift](../Sources/PoECore/GameData.swift) | Find aligned Vision text lines, use tooltip colors and layout to infer item fields, and match names and modifiers against the dictionary. |
| Output | [ItemText.swift](../Sources/PoECore/ItemText.swift) | Reject unrecognized items. Format plain text for the clipboard or advanced text with modifier headers for EE2. OCR cannot reliably infer every prefix, suffix or tier. |
| Coordination | [ItemCheck.swift](../Sources/EE2OnGeForceNOW/ItemCheck.swift), [Toast.swift](../Sources/EE2OnGeForceNOW/Toast.swift) | Show progress immediately and load EE2 alongside OCR for Control+D. Retry an unrecognized frame once, at least 300 ms after the first attempt began. A newer request or Esc cancels pending work. |
| Display | [EE2Window.swift](../Sources/EE2OnGeForceNOW/EE2Window.swift) | Host EE2 in a nonactivating AppKit panel on the side opposite the cursor. Reuse an open panel for the next check. Close it when the stream loses focus or EE2 exits. |

### Diagnose a silent shortcut

Use one [annotated session tap](https://developer.apple.com/documentation/coregraphics/cgeventtaplocation)
for both shortcuts. The earlier HID tap missed input in a reported fullscreen session. Installing both could
process a single key twice. If the active tap fails, Input Monitoring can still provide a listen-only tap.
Only handled Control+D and Esc presses can be swallowed. Control+C always passes through.

The menu reports the last matching shortcut before the game-title check. Missing Screen Recording access
can hide the title itself. A positive preflight alone leaves capture untested. Both the menu test and item
checks use ScreenCaptureKit. A [permission denial](https://developer.apple.com/documentation/screencapturekit/scstreamerror/code)
survives a positive preflight, while cancellation leaves the previous status intact. Other capture errors
have a separate status. See [macOS recovery](MACOS.md) for stale grants and EE2 signing issues.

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
4. EE2 saves settings changed in a browser client, such as the league, only when that page receives `blur`.
   The native panel closes without blurring it. Before releasing a panel that was visible, the wrapper dispatches
   `blur` and waits until EE2's WebSocket has sent `CLIENT->MAIN::save-config`.

EE2 1.0.101 hides unique stats with no roll bounds. When the English panel reports an empty list for
a unique, the wrapper clicks **Hidden** once. That toggle replaces the visible list, so leave it off
when any filters are already visible. This does not select stats or invent ranges.

EE2 can also combine a rune with other modifiers in a total and omit its individual filter.
For items with `(rune)` lines, the wrapper looks up the current item's Vue `FiltersBlock` in the
embedded client. It adds unchecked **Augment** rows for missing numeric rune filters using EE2's
parsed sources, rolls and trade IDs. Existing filters and totals stay intact. If EE2 changes its Vue
structure, check `#app._vnode`, `item.statsByType` and `stats` first. The ordinary paste still works
when the component is absent. A useful check is **Adds 6 to 10 Cold Damage** on a Primal Talisman.
The label should retain both numbers and selecting it should enable `rune.stat_1037193709` with a minimum
of 8. On a sceptre, send `Grants Skill:` in a separate section so EE2 can assign the skill a trade ID.

The same EE2 version reads its optional currency overview by looking for the closing braces of a
nested sparkline. On Standard, an Exalted Orb record with a null price and no sparkline caused it to
parse two adjacent records as one and discard a valid trade result. The embedded client now excludes
incomplete rows from its own `overviewData.json` response. Trade search, listing responses and EE2's
installed files are untouched. Recheck this workaround when upgrading EE2.

When the saved league is missing or has ended, EE2 1.0.101 picks the third entry from
`/api/trade2/data/leagues`. It expects Standard and Hardcore first, but GGG now lists the challenge league
first, so EE2 picked Standard. The embedded client moves Standard and Hardcore to the front of that response.
Upstream still had this fallback in 1.0.104.

If copying works but the panel fails, check EE2's local client and these selectors first. Use the live test
below after updating EE2 or changing the advanced item format.

## Run tests

From the repository root, run the offline suite.

```sh
swift test -c release
```

It covers shortcut matching, permission states, eligible window titles, synthetic tooltips, real screenshots,
parsing and both text formats. [EE2ClientTests](../Tests/EE2OnGeForceNOWTests/EE2ClientTests.swift)
use a detached web view with local data to test rune and unique filters, incomplete price records, league order
and settings saves.
Two system tests are opt-in. To test EE2, start it in English on a Mac
with a graphical session, then run

```sh
POE_EE2_LIVE=1 swift test -c release --filter EE2WindowTests
```

The [integration test](../Tests/EE2OnGeForceNOWTests/EE2WindowTests.swift) briefly displays the real EE2 panel.
It checks a ring and then gloves, the panel's fullscreen settings, clipboard preservation and dismissal after
simulated focus loss. Closing the panel saves EE2's current settings. Avoid changing the clipboard during the test.
A second test loads EE2's client without a window. It checks the league order and that EE2 sends its settings
when asked, dropping that message so EE2's config stays unchanged.

The [keyboard test](../Tests/EE2OnGeForceNOWTests/ShortcutTests.swift) requires the test runner to have
Input Monitoring access. It checks the enabled tap location and key-down/up mask using WindowServer, first
in listen-only mode and then in active mode if Accessibility is available. It sends no keys.

```sh
POE_INPUT_LIVE=1 swift test -c release --filter ShortcutTests
POE_INPUT_LIVE=1 POE_EE2_LIVE=1 swift test -c release
```

For a manual check, follow [Run and check an item](../README.md#run-and-check-an-item) in a fullscreen stream.
Repeat with a directly attached keyboard and remote-control input when available. Check the received time
in the menu for both shortcuts. Verify one panel per press, Control+C copying, Esc dismissal, and that moving
the pointer leaves the panel open. Switching away should dismiss it. The launcher should pass through the
keys without a panel, toast or clipboard change.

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
`SCRATCH`, `APP`, `BUNDLE_ID` and `SIGNING_IDENTITY` can go in `scripts/local.env`. The installer sources this
ignored file as shell code. Use only settings you trust. It stops the executable at the install path.
Only a default installation migrates the old wrapper, checking the bundle ID and EE2 capture description
before archiving it. The installer also checks the signature of EE2 in `/Applications` without modifying it.

By default the installer uses the first valid Apple Development identity, falling back to ad hoc signing.
To pin an identity, run `security find-identity -v -p codesigning` and set `SIGNING_IDENTITY` to the chosen
certificate's 40-character hash in `scripts/local.env`. Use `SIGNING_IDENTITY=-` to test ad hoc signing.
The build version uses the executable's modification time. Reinstalling an unchanged build can keep
the same ad hoc signature. Changed ad hoc builds can require fresh grants.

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

Run on `main` with a clean working tree. Both files include only committed content. The ZIP contains the
current source tree and the bundle also preserves history.

```sh
mkdir -p build
git archive --format=zip --prefix=EE2-OCR/ --output=build/EE2-OCR-source.zip HEAD
git bundle create build/EE2-OCR.bundle HEAD refs/heads/main
git bundle verify build/EE2-OCR.bundle
unzip -tq build/EE2-OCR-source.zip
```
