# EE2 on GeForce NOW

Check **Path of Exile 2** items in **Exiled Exchange 2 (EE2)** while playing through GeForce NOW on a Mac.
Hover an item and press **Control+D**. The wrapper reads the English tooltip with Apple Vision and opens
EE2's own price checker over the stream, including in fullscreen. EE2 handles leagues, filters and prices.

| Shortcut | What happens |
| --- | --- |
| **Control+D** | Open or update the EE2 panel. Your Mac clipboard stays unchanged. |
| **Control+C** | Copy plain item text to the Mac clipboard. Works with EE2 closed. |
| **Esc** | Cancel a check or close the panel. |

## Requirements

- macOS 14 or newer.
- [GeForce NOW for Mac](https://www.nvidia.com/en-us/geforce-now/download/) with Path of Exile 2 set to English.
- [Exiled Exchange 2 for macOS](https://github.com/Kvan7/exiled-exchange-2/releases) in `/Applications` for price checks. Use English and select your league in EE2. Tested with EE2 1.0.101.
- Swift 5.10 or newer and the macOS 14 SDK or newer. Check with `swift --version` and `xcrun --show-sdk-version` in Terminal. If the developer tools are missing, run `xcode-select --install` and finish the installer.

## Install from source

1. Open the wrapper source in Terminal. If you have **EE2-OCR-source.zip**, double-click it in Downloads, then run

   ```sh
   cd "$HOME/Downloads/EE2-OCR"
   ```

   To clone the private repository with an authorized GitHub account instead, run

   ```sh
   git clone https://github.com/wende/ee2-on-geforce-now.git
   cd ee2-on-geforce-now
   ```

   If you already have a clone, use the directory containing `Package.swift` on `main`.
   The [developer guide](docs/DEVELOPMENT.md) also covers cloning from a Git bundle.

2. Build and install the wrapper. This quits and replaces the installed copy in `~/Applications`.

   ```sh
   ./scripts/build_app.sh
   ```

   The installer bundles the offline item dictionary. It prints a warning if it uses **ad hoc signing**.
   After an ad hoc rebuild, macOS can reject existing permissions even while their switches show **On**.
   See [Restore access after a rebuild](#restore-access-after-a-rebuild).

   When upgrading from 0.1, the installer archives the old `~/Applications/PoEPriceCheck.app` in
   `~/Library/Application Support/EE2 on GeForce NOW/Backups/` and prints the ZIP path. Update any login
   item or Dock shortcut that pointed to the old copy.

3. Start the wrapper.

   ```sh
   open "$HOME/Applications/EE2 on GeForce NOW.app"
   ```

   Look for the **circled dollar sign** in the menu bar. The app runs without a Dock icon or a main window.

## First launch

For price checks, launch **Exiled Exchange 2** from `/Applications` and grant **EE2** its own
Accessibility access if it asks. Wait about 20 seconds and try **Open in Browser** in EE2.
If EE2 quits or keeps asking even with access enabled, see [EE2 quits at startup](#ee2-quits-at-startup).
You can still use Control+C without EE2.

In **System Settings → Privacy & Security**, enable the following for **EE2 on GeForce NOW**.
On some macOS versions, Accessibility is under **Device Control and Data Access**.

| Permission | Purpose |
| --- | --- |
| Screen Recording (Screen & System Audio Recording on some versions) | Read the visible item tooltip. |
| Input Monitoring | Detect the shortcuts while GeForce NOW has the keyboard. |
| Accessibility (optional) | Keep handled Control+D and Esc presses from reaching the game. Control+C still passes through. |

Choose **Quit EE2 on GeForce NOW** and reopen the wrapper after changing permissions.
Open the dollar-sign menu and choose **Test Screen Recording…**. It captures one frame of the main
screen and discards it. Look for **Screen Recording verified** and **Listening** in the menu.
An exclamation mark beside the dollar sign means the keyboard listener or screen capture needs attention.

## Run and check an item

1. Open **Exiled Exchange 2** and **EE2 on GeForce NOW**. On later launches you can open both from Terminal.

   ```sh
   open -a "Exiled Exchange 2"
   open "$HOME/Applications/EE2 on GeForce NOW.app"
   ```

2. Start **Path of Exile 2** in GeForce NOW. Open your inventory and hover a rare item until the tooltip is fully visible.
3. Press **Control+D** once. Look for **Reading item…**, then the EE2 panel on the opposite side of the screen.
   Check the league and rolls, select the stats you want, and click **Search**. Press **Esc** to close.
4. To check copying, hover the item again and press **Control+C**. After **Copied item**, switch to TextEdit and paste
   with **Command+V**. You should see the item name, rarity and modifiers.

For **runes**, look for the **Augment** label in the stat list. EE2 already counts rune bonuses in
totals such as DPS. Check the separate row only if you want to require that rune modifier in the search.
For example, **Adds 6 to 10 Cold Damage** shows a minimum of **8** because EE2 searches by average damage.
Control+C marks the line with `(rune)`.

For **unique items**, EE2 can search by name and base immediately. **Stats ignored** means the current
search has no stat filters selected. If EE2 hides every roll, the wrapper opens **Hidden** for you.
Select the rolls you want to compare and set their limits. EE2 may show a combined stat such as total
mana. Control+C gives you the individual lines from the tooltip.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Neither shortcut responds | Press **Control** (⌃) + D once and check the time next to **Listening** in the dollar-sign menu. If it didn't change, check Input Monitoring and try a directly attached keyboard to rule out remote input filtering. |
| The shortcut time changed but nothing appeared | Run **Test Screen Recording…**. If it works, check the frontmost stream title for “GeForce NOW” and either “Path of Exile 2” or “Path of Exile II”. The launcher alone won't trigger a check. |
| Screen Recording blocked | Follow [Restore access after a rebuild](#restore-access-after-a-rebuild), even if the switch is on. |
| Copy works but the panel won't open | Start or restart EE2, wait for it to finish loading and try **Open in Browser** in EE2. The wrapper uses that local interface. No extra EE2 hotkey is required. |
| EE2 keeps returning to Standard | Update the wrapper to 0.2.3 or later. In the EE2 panel, click the cog, select your league under **Price check** and click **Save**. The wrapper saves EE2's settings when the panel closes. A league chosen in the panel's trade filters applies only to the current search. |
| Trade site request failed with a JSON parse error | Update the wrapper to 0.2.1 or later. It skips incomplete currency estimates that can break listing display in EE2 1.0.101. If the error persists, check the selected league and try **Retry**. |
| Unrecognized item or incorrect rolls | Wait for the stream to sharpen and keep the tooltip visible. Compare the copied text with the tooltip. OCR can miss digits, especially on compressed frames. |
| Missing OCR dictionary | Run the install script and open the installed `.app`. Running the Swift executable directly skips the bundled dictionary. |

### Restore access after a rebuild

1. Quit the wrapper. Remove the stale entry for the affected permission in Privacy & Security,
   including any entry still listed as **PoEPriceCheck** for this wrapper.
2. Reopen `~/Applications/EE2 on GeForce NOW.app` to request access. If the picker disables **Open**,
   use the [app-specific reset commands](docs/MACOS.md#reset-a-wrapper-permission) to get a fresh prompt.
   Screen Recording and Input Monitoring are separate grants. Re-enable optional Accessibility separately.
3. Quit and reopen the wrapper again, then run **Test Screen Recording…** and check **Listening**.

Use the same Apple Development identity for each build when available. The [developer guide](docs/DEVELOPMENT.md#build-and-update-the-dictionary)
explains how to choose one.

### EE2 quits at startup

If EE2 exits after about 15 seconds or the installer reports a signature warning, check the EE2 bundle.

```sh
codesign --verify --deep --strict --verbose=1 "/Applications/Exiled Exchange 2.app"
```

We reproduced a bundle signature failure in the [official 1.0.101 universal DMG](https://github.com/Kvan7/Exiled-Exchange-2/releases/tag/v1.0.101).
See [EE2 on macOS](docs/MACOS.md#exiled-exchange-2-quits-at-startup) for the verified checksum, recovery options
and how to reset only EE2's Accessibility grant. The installer leaves EE2 and your privacy settings unchanged.

## Update or uninstall

To update an unmodified clone, run `git pull --ff-only` on `main`, rerun the installer and reopen the wrapper.
If your clone has the one-line event tap fix from 0.1, [save it before updating](docs/DEVELOPMENT.md#upgrading-a-locally-patched-clone).
To uninstall, quit from the menu bar and move `~/Applications/EE2 on GeForce NOW.app` to the Trash.

## Privacy and development

The wrapper keeps only the last matching Control+D or Control+C and its time in memory, even outside the game.
An item check captures the display under the pointer on demand and processes the image in memory on your Mac.
Control+D passes reconstructed text to EE2's local client. Only Control+C writes to the clipboard.
EE2 makes its own network requests for trade data.

See the [developer guide](docs/DEVELOPMENT.md) for the code layout, tests, OCR dictionary and packaging steps.

Based on [FuzzySideUp's PoEPriceCheck](https://github.com/FuzzySideUp/PoEPriceCheck) under the [MIT license](LICENSE).
Game content belongs to Grinding Gear Games. This project is independent of Grinding Gear Games, NVIDIA and Exiled Exchange 2.
