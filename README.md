# EE2 OCR for GeForce NOW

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

2. Build and install the app. **This quits any running PoEPriceCheck process and replaces `~/Applications/PoEPriceCheck.app`.**
   Keep a copy first if you use the original app.

   ```sh
   ./scripts/build_app.sh
   ```

   The script bundles the offline item dictionary and signs the app with an available Apple Development identity
   or an ad hoc signature. It keeps the original PoEPriceCheck name and bundle ID for existing permission grants.

3. Start the wrapper.

   ```sh
   open "$HOME/Applications/PoEPriceCheck.app"
   ```

   Look for the **circled dollar sign** in the menu bar. The app runs without a Dock icon or a main window.

## First launch

In **System Settings → Privacy & Security**, enable the following for **PoEPriceCheck**.
The menu bar icon links to missing permissions.

| Permission | Purpose |
| --- | --- |
| Screen Recording (Screen & System Audio Recording on some versions) | Read the visible item tooltip. |
| Input Monitoring | Detect the shortcuts while GeForce NOW has the keyboard. |
| Accessibility (optional) | Keep handled Control+D and Esc presses from reaching the game. Control+C still passes through. |

Choose **Quit PoEPriceCheck** from the menu bar and reopen the app after granting permissions.

## Run and check an item

1. Open **Exiled Exchange 2** and **PoEPriceCheck**. On later launches you can open both from Terminal.

   ```sh
   open -a "Exiled Exchange 2"
   open "$HOME/Applications/PoEPriceCheck.app"
   ```

2. Start **Path of Exile 2** in GeForce NOW. Open your inventory and hover a rare item until the tooltip is fully visible.
3. Press **Control+D** once. Look for **Reading item…**, then the EE2 panel on the opposite side of the screen.
   Check the league and rolls, select the stats you want, and click **Search**. Press **Esc** to close.
4. To check copying, hover the item again and press **Control+C**. After **Copied item**, switch to TextEdit and paste
   with **Command+V**. You should see the item name, rarity and modifiers.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| No response to Control+D | Use **Control** (⌃), keep the game in front and check permissions in the dollar-sign menu. The stream window title must include both “GeForce NOW” and “Path of Exile 2” or “Path of Exile II”. The launcher alone won't trigger a check. |
| Copy works but the panel won't open | Start or restart EE2, wait for it to finish loading and try **Open in Browser** in EE2. The wrapper uses that local interface. No extra EE2 hotkey is required. |
| Unrecognized item or incorrect rolls | Wait for the stream to sharpen and keep the tooltip visible. Compare the copied text with the tooltip. OCR can miss digits, especially on compressed frames. |
| Missing OCR dictionary | Run the install script and open the installed `.app`. Running the Swift executable directly skips the bundled dictionary. |
| Permissions stopped working after a rebuild | Quit the app, re-enable access for the installed copy in System Settings and reopen it. |

**Update** by running the install script again from the new source and reopening the app.
**Uninstall** by quitting from the menu bar and moving `~/Applications/PoEPriceCheck.app` to the Trash.

## Privacy and development

The wrapper listens for shortcuts. An item check captures the display under the pointer on demand and processes
the image in memory on your Mac. Control+D passes reconstructed text to EE2's local client. Only Control+C writes
to the clipboard. EE2 makes its own network requests for trade data.

See the [developer guide](docs/DEVELOPMENT.md) for the code layout, tests, OCR dictionary and packaging steps.

Based on [FuzzySideUp's PoEPriceCheck](https://github.com/FuzzySideUp/PoEPriceCheck) under the [MIT license](LICENSE).
Game content belongs to Grinding Gear Games. This project is independent of Grinding Gear Games, NVIDIA and Exiled Exchange 2.
