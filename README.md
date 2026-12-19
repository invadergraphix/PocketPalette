<p align="center"><img src="Assets/B2-B.png" width="112" alt="Pocket Palette"></p>

# Pocket Palette

**English** · [日本語](README.ja.md)

A native macOS editor for the **M-VAVE SMC-PAD Pocket**. Set pad colors, edit MIDI notes and back up all four presets over USB. Built with SwiftUI and CoreMIDI.

**v0.9.2 · Development build** — Independent project by INVADERGRAPHIX. Not affiliated with or endorsed by M-VAVE.

> [!IMPORTANT]
> **Back up all four presets before editing.** Clicking a color swatch sends it to the active pad immediately. **Save All Four Presets to Device** overwrites all four presets retained after power-off, including those you are not viewing. Keep USB and power connected until verification finishes.

## Build and launch

- macOS 13 or later is the deployment target. Tested on Apple silicon. Intel Macs and other firmware versions have not been verified.
- Use Xcode 15 or later with Swift 5.9 or later and the macOS SDK. No third-party packages are required.
- Connect one SMC-PAD Pocket via USB. Bluetooth, other controllers and non-Note pad editing are outside the current scope.

From the project root, run:

```sh
./build-app.sh
open "Pocket Palette.app"
```

This creates a locally signed development app in the project folder. It uses an ad hoc signature and is not Apple-notarized. You can also open `Package.swift` in Xcode to work on the code. Use the script for the app bundle, icon and version information.

## First session

1. Quit MidiSuite and any other editor using the Pocket. Click **Connect & Read** (⌘R). Check the active preset and bank in the USB indicator.
2. Choose **Presets → Back Up All Four Presets…** and select a folder. Keep the new folder intact, including `Preset-1.spp` through `Preset-4.spp` and `SHA256SUMS`.
3. Use **PRESET** and **BANK** to preview another bank. **Back** returns to the active bank. **Activate** changes the device after confirmation. If you switch banks on the hardware, click **Reload**.
4. Select a pad in the active bank. Click a swatch to send a color, or use **+** and **Send** for a custom color. **Edit MIDI… → Send Settings** writes the note, channel, minimum and maximum velocity, and LED value.
5. To keep the current settings across power cycles, review all four presets before choosing **Presets → Save All Four Presets to Device…**. The app creates a backup of the current state first. That backup may already contain your edits.

**Follow Pads** selects a pad when an incoming note and channel match exactly one pad. Double-click a bank name or pad to rename it. Names are stored on this Mac by preset, bank and pad position. They are shared across devices in the same user account and are not included in preset files. Open **Settings** (⌘,) to change language or appearance.

## Copy, restore and recover

- **Copy** — View the source preset, choose **Presets → Copy Pads from Preset …** and select the destination.
- **Restore** — View the destination preset, choose **Presets → Import .spp into Preset …** and select the corresponding original file. Check the destination number before confirming. Repeat separately for each preset you want to restore.
- Both operations back up all four presets first. They require all 112 pads in both source and destination to use a supported Note format. They update Note settings, RGB and LED values, preserving the destination bank selection and other trailing settings. They do not perform a permanent save. This is not a full device backup. Global settings and firmware are excluded.
- When a sibling `SHA256SUMS` file exists, import checks the selected file against it. A standalone export without a checksum receives format checks only. Keep the original filenames and use trusted backups.

**If USB disconnects or a write fails**, some changes may already have reached the device. There is no automatic rollback. Reconnect one Pocket, click **Connect & Read** and inspect the results before retrying or restoring. Do not repeat a permanent save just because the acknowledgement was lost.

## Development and testing

```sh
sh Checks/offline.sh
```

The offline suite needs no hardware. It checks MIDI framing and acknowledgements, simulated device selection, interrupted restores, file integrity, dialog handling, local names and preferences. The USB unplug test on hardware covered idle and read operations. Interruptions during pad writes were simulated.

| Path | Contents |
| --- | --- |
| [Sources/PocketPalette](Sources/PocketPalette) | SwiftUI editor, settings, local names and backups |
| [Sources/PadMIDI](Sources/PadMIDI) | C transport and preset handling |
| [Assets](Assets) | App icon and About artwork |
| [Checks](Checks) | Offline regression tests |

When reporting a problem, include the app version, macOS version, Mac model, firmware if known, and reproduction steps. Please omit personal presets, MIDI captures and signing credentials.

## License and branding

© INVADERGRAPHIX · **Pocket Palette License 1.0** · Source available

- **Use it for work.** Paid shows, music sales, studio work and independent monetized reviews are welcome. Private and internal modifications need not be published.
- **Redistribute for free with source.** Provide public, free, registration-free access to the complete source for the exact version you distribute. Maintain access while distributing it and for **at least three years after your last distribution**. Keep the notices and include both the license and the brand guidelines.
- **Ask first about monetization.** Selling the app or a derivative, paid bundles, in-app ads, and soliciting or accepting donations or sponsorship for the app or its development require **prior written permission**. This applies even if you change the name and design.
- **Give derivative releases their own identity.** Use a distinct name, icon, symbol and bundle ID. Keep the original attribution. Development forks and product releases have different branding rules.

Read the [software license](LICENSE.md) and [brand guidelines](BRAND_GUIDELINES.md) for the full terms. Both are included in the built app under `Contents/Resources/Legal/`. To request permission, open a **Permission request** issue with a nonconfidential summary. A request is not approval.
