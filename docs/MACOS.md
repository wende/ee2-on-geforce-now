# macOS permissions and EE2 startup

The two apps have separate permissions. **EE2 on GeForce NOW** reads the tooltip and listens for shortcuts.
**Exiled Exchange 2** runs its own local browser client. Control+C works while EE2 is closed, which makes it
a useful way to test the wrapper on its own.

## Reset a wrapper permission

Use this if Privacy & Security shows an old grant or the app picker disables **Open** after an update.
Quit **EE2 on GeForce NOW**. Run **only the command for the affected permission** in Terminal.
Each command removes that decision for the specified bundle ID. You still need to approve access yourself.

| What the wrapper shows | Command |
| --- | --- |
| Screen Recording blocked | `tccutil reset ScreenCapture io.github.poepricecheck` |
| Shortcuts unavailable | `tccutil reset ListenEvent io.github.poepricecheck` |
| Accessibility fails to take effect (optional) | `tccutil reset Accessibility io.github.poepricecheck` |

The wrapper keeps its original bundle ID, `io.github.poepricecheck`, for continuity with signed 0.1 builds.
If you changed `BUNDLE_ID` in `scripts/local.env`, substitute your ID. A separate copy of the original app
using that same ID may also need access again.

1. Run `open "$HOME/Applications/EE2 on GeForce NOW.app"`. Follow the Screen Recording or Input Monitoring prompt.
   For optional Accessibility, use the dollar-sign menu to open the settings pane and enable the installed app.
2. Quit and reopen the wrapper. Choose **Test Screen Recording…** and check for **Screen Recording verified**.
   **Allowed · Untested** means macOS passed the permission check but the app has yet to capture a frame.
3. Press Control+D in the game. If the time beside **Listening** updates, the shortcut reached the wrapper.
   A failed capture and an unrecognized tooltip are separate problems. See [Troubleshooting](../README.md#troubleshooting).

Apple documents [how to reset one app's access](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos)
and [why ad hoc signatures can cause privacy permission problems](https://developer.apple.com/forums/thread/751658).

## Exiled Exchange 2 quits at startup

The reported symptom on macOS 27.2.1 was an exit after about 15 seconds with Accessibility enabled.
The system log included `Failed to match existing code requirement` for `com.electron.exiled-exchange-2`.
Related upstream reports include [#215](https://github.com/Kvan7/Exiled-Exchange-2/issues/215)
and [#427](https://github.com/Kvan7/Exiled-Exchange-2/issues/427).

Quit **Exiled Exchange 2**. Check the installed bundle in Terminal.

```sh
codesign --verify --deep --strict --verbose=1 "/Applications/Exiled Exchange 2.app"
```

- If verification succeeds, leave the signature in place. If Accessibility still fails, skip to
  [refresh EE2's grant](#refresh-ee2s-grant).
- If verification fails, prefer a fresh, correctly signed build from the
  [official releases](https://github.com/Kvan7/Exiled-Exchange-2/releases). Inspect any unexpected failure
  before granting an app Accessibility access.

### What we verified in 1.0.101

The [official universal DMG](https://github.com/Kvan7/Exiled-Exchange-2/releases/tag/v1.0.101) matched the published SHA-256
digest below. On the read-only disk image, `codesign --verify --deep --strict` reported
`code object is not signed at all`. The executable had a linker signature with identifier `Electron`,
an unbound Info.plist and no sealed resources. A locally signed test copy passed bundle verification.
These observations apply to this exact download.

```sh
cd "$HOME/Downloads"
echo '6d4c7d6bef8dadff2ea26d93ab0b1efc1c1835b82b16e397ceb0e3062d579b47  Exiled-Exchange-2-1.0.101-universal.dmg' | shasum -a 256 --check
```

### Optional local workaround for that release

Use this only if the checksum prints **OK**, you trust the official release, and you need this exact build.
Save a backup of your existing app. Copy **Exiled Exchange 2.app** from the verified DMG into `/Applications`
and quit it. Confirm the fresh copy has the specific signature failure above. If the checksum differs, the
bundle already verifies, or the failure differs, stop here.

This command replaces the local signatures, including nested code. An ad hoc signature cannot establish
publisher identity. An EE2 update can replace it. The wrapper never runs this command for you.

```sh
codesign --force --deep --sign - "/Applications/Exiled Exchange 2.app" &&
  codesign --verify --deep --strict --verbose=1 "/Applications/Exiled Exchange 2.app"
```

### Refresh EE2's grant

Once verification succeeds, quit EE2 and reset **only EE2's Accessibility decision**.

```sh
tccutil reset Accessibility com.electron.exiled-exchange-2
open "/Applications/Exiled Exchange 2.app"
```

Approve **Exiled Exchange 2** in Privacy & Security. Quit and reopen EE2, wait about 20 seconds and
confirm **Open in Browser** works. Then retry Control+D. No wrapper permission reset is needed for this step.
