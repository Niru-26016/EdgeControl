<p align="center">
  <img src="Assets/logo.png" width="96" alt="EdgeControl Logo" />
</p>

<h1 align="center">EdgeControl</h1>

**EdgeControl** turns the edges and corners of your MacBook Force Touch trackpad into tactile hardware and media controls — complete with native macOS OSD bars, pointer freeze while sliding, and palm/wrist rejection.

```
         ┌───────────────────────────────────────────┐
   [TL]  │  TOP EDGE (y ≥ 0.94, horizontal slide)    │  [TR]
   Corner│  ◀── decrease   Backlight   increase ──▶  │Corner
┌────────┼───────────────────────────────────────────┼────────┐
│ LEFT   │                                           │  RIGHT │
│ (x≤.04)│                                           │(x≥.96) │
│ Display│            Normal Trackpad Area           │  Sound │
│ Bright │                                           │ Volume │
├────────┴───────────────────────────────────────────┴────────┤
│  [BL] Corner                                  [BR] Corner   │
└─────────────────────────────────────────────────────────────┘
```

## Features

- **3 Configurable Edge Sliders (Left, Top, Right)**
  - Map each edge independently via menu bar dropdown to **Brightness**, **Sound**, **Backlight** (keyboard brightness), or **None**.
  - Default mapping: Left → Display Brightness, Top → Keyboard Backlight, Right → System Sound.
- **4 Configurable Corner Double-Tap Actions**
  - Assign **Top-Left**, **Top-Right**, **Bottom-Left**, and **Bottom-Right** independently:
    - **4 Screenshot Modes:** `Screenshot (Drag → Copy)`, `Screenshot (Drag → Desktop)`, `Screenshot (Full → Copy)`, `Screenshot (Full → Desktop)`
    - **Media & System:** `Mute / Unmute`, `Play / Pause`, `Next Track`, `Previous Track`
    - **Quick Launch & Productivity:** `Spotlight Search`, `Voice Dictation`, `Emoji & Symbols`, `Mission Control`, `Show Desktop`, `Lock Screen`, `Sleep Display`, `Toggle Dark Mode`
  - Out-of-the-box defaults: Top-Left → `Screenshot (Drag → Copy)`, Top-Right → `Emoji & Symbols`, Bottom-Left → `Sleep Display`, Bottom-Right → `Voice Dictation`.
  - Bottom corners include a `0.4s` post-keypress typing cooldown so thumbs don't misfire while typing.
- **Native macOS OSD (`MenuBarAgent`) + Fallback HUD**
  - Uses 1/16th HID media key events (`IOHIDPostEvent`) when Accessibility is granted so macOS renders its built-in brightness, volume, and keyboard backlight bars in exact 1:1 sync.
  - Falls back automatically to direct `DisplayServices` / `CoreAudio` / `CoreBrightness` + a frosted SwiftUI capsule HUD if Accessibility isn't granted yet.
- **Always-On Cursor Freeze While Sliding**
  - Installs a lightweight `.cghidEventTap` `CGEventTap` (enabled only while sliding) plus `CGWarpMouseCursorPosition` snap-back so the pointer stays visibly locked in place until you lift your finger, guarded by a `0.8s` watchdog and exit cleanup.
- **Always-On Palm & Wrist Rejection**
  - Filters oversized edge contacts using `OpenMultitouchSupport` elliptical axis (`majorAxis`, `minorAxis`) and capacitance (`total`) before activating gestures.
- **Haptic Feedback & Persistent Preferences**
  - Subtle Force Touch alignment pulses (`NSHapticFeedbackManager`) paired with `UserDefaults` persistence for every edge, corner, and toggle.

---

## Requirements

- macOS 15+ (Apple Silicon built-in Force Touch trackpad)
- Xcode or Apple Command Line Tools (Swift 6.2+)
- Python 3 (for `package-app.py`)

---

## Install

### Option 1: Download Prebuilt App
Download **`EdgeControl-v1.0.0-macOS.zip`** from the [Releases](https://github.com/Niru-26016/EdgeControl/releases) page, unzip, drag `EdgeControl.app` into `/Applications`, and run:

```bash
xattr -dr com.apple.quarantine /Applications/EdgeControl.app
```

*(Cleared because the release is ad-hoc signed rather than Apple Developer notarized.)*

### Option 2: Build from Source

```bash
git clone https://github.com/Niru-26016/EdgeControl.git
cd EdgeControl
python3 package-app.py --release --install
open /Applications/EdgeControl.app
```

### Permissions Setup
EdgeControl shows a built-in **Setup Permissions** checklist at the top of the menu bar popover until all three are granted (and enables **Launch at login** automatically on first launch, toggleable anytime):
1. **Accessibility** (**System Settings → Privacy & Security → Accessibility**): Required for macOS's native `MenuBarAgent` OSD bars, media key corners, all 4 native Screenshot shortcuts, Spotlight Search, Voice Dictation, Emoji & Symbols, and the `CGEventTap` cursor freeze *(meaning no Screen Recording permission is required unless macOS screenshot hotkeys are disabled)*.
2. **Input Monitoring** (**System Settings → Privacy & Security → Input Monitoring**): Allows global trackpad touch event monitoring when prompted by macOS.
3. **Automation (`System Events`)** (**System Settings → Privacy & Security → Automation**): Used for Dark Mode toggle and fallback `Edit → Start Dictation…` if modifier double-press Dictation is disabled.

---

## Architecture

| File | Role |
|---|---|
| `Sources/EdgeControl/EdgeControlApp.swift` | SwiftUI `MenuBarExtra` popover with Setup Permissions, Edge/Corner pickers & Login toggle |
| `Sources/EdgeControl/EdgeControlModel.swift` | Trackpad gesture state machine, thresholds, and haptics |
| `Sources/EdgeControl/EdgeControlConfig.swift` | Persisted `EdgeAction`, `CornerAction`, and `EdgeControlSettings` store |
| `Sources/EdgeControl/AppServices.swift` | `SMAppService.mainApp` Launch at Login and macOS TCC permission checks/prompts |
| `Sources/EdgeControl/TouchFilter.swift` | Palm/wrist rejection (`majorAxis`/`minorAxis`/`total`) and 4-corner double-tap detection |
| `Sources/EdgeControl/CursorFreeze.swift` | `CGEventTap` pointer freeze with `CGWarpMouseCursorPosition` and fail-safes |
| `Sources/EdgeControl/ActionRouter.swift` | Dispatches edge adjustments and 16 corner actions |
| `Sources/EdgeControl/SystemOSD.swift` | `IOHIDPostEvent` driver for native macOS HUD bars and media keys |
| `Sources/EdgeControl/SystemShortcuts.swift` | `CGEvent` keyboard/Dictation shortcut synthesizer with `System Events` fallback |
| `Sources/EdgeControl/HUDOverlay.swift` | Frosted SwiftUI capsule fallback HUD (`NSPanel`) |
| `Sources/EdgeControl/DisplayBacklight.swift` | Dynamic `DisplayServices` wrapper for built-in display backlight |
| `Sources/EdgeControl/AudioOutput.swift` | `CoreAudio` default output scalar volume and mute controller |
| `Sources/EdgeControl/KeyboardBacklight.swift` | Dynamic `CoreBrightness` (`KeyboardBrightnessClient`) wrapper |
| `package-app.py` | Portable `.app` bundler, `.zip` packager, and ad-hoc code signer |

---

## License & Credits

- Released under the [MIT License](LICENSE).
- Global multitouch trackpad input powered by [Kyome22/OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) (MIT License).
