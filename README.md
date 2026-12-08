<p align="center">
  <img src="Assets/logo.png" width="96" alt="EdgeControl Logo" />
</p>

<h1 align="center">EdgeControl</h1>

<p align="center">
  Trackpad hot corners and edge sliders for macOS — turn the edges and corners of your MacBook Force Touch trackpad into tactile hardware sliders and quick shortcuts in pure Swift.
</p>

<p align="center">
  <a href="https://github.com/Niru-26016/EdgeControl/releases/latest"><img src="https://img.shields.io/badge/release-v1.0.0-007aff?style=flat-square" alt="Release v1.0.0" /></a>
  <img src="https://img.shields.io/badge/macOS-15%2B%20Apple%20Silicon-black?style=flat-square&logo=apple" alt="macOS 15+ Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-6.2-f05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.2" />
  <img src="https://img.shields.io/badge/zip-~1.8%20MB-34c759?style=flat-square" alt="Size ~1.8 MB" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue?style=flat-square" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="#demo">Demo</a> •
  <a href="#why-edgecontrol">Why</a> •
  <a href="#features">Features</a> •
  <a href="#install">Install</a> •
  <a href="#permissions--privacy">Permissions</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#contributing">Contributing</a>
</p>

---

## Demo

<p align="center">
  <a href="Assets/edgecontrol-launch.mp4">
    <img src="Assets/demo.gif" width="760" alt="EdgeControl Demo — Click to watch full 1080p video with audio" />
  </a>
</p>

<p align="center">
  <a href="Assets/edgecontrol-launch.mp4"><strong>▶ Watch the full 1080p launch video with audio (MP4)</strong></a>
</p>

---

## Why EdgeControl?

Modern Apple Silicon MacBooks removed the physical keyboard backlight keys, forcing you into Control Center every time you work in a dark room. Most trackpad edge utilities also let your cursor jump across the screen whenever you slide along an edge.

**EdgeControl** fixes both in **1,715 lines of pure Swift** — zero Electron, zero telemetry, and under `2 MB` zipped.

---

## Trackpad Layout

```text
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

---

## Features

### 3 Customizable Edge Sliders
Map **Left**, **Top**, and **Right** edges independently from the menu bar popover to **Brightness**, **Sound**, **Backlight**, or **None**:

| Edge | Zone | Default Action |
|---|---|---|
| **Left** | `x ≤ 0.04` (vertical slide) | Display Brightness |
| **Top** | `y ≥ 0.94` (horizontal slide) | Keyboard Backlight |
| **Right** | `x ≥ 0.96` (vertical slide) | System Sound |

### 4 Double-Tap Trackpad Hot Corners (16 Built-In Actions)
Double-tap any `12%` corner (`[TL]`, `[TR]`, `[BL]`, `[BR]`), with a `0.4s` post-keypress cooldown on bottom corners so palms/thumbs never misfire while typing.

| Corner | Out-of-the-Box Default |
|---|---|
| **Top-Left** | `Screenshot (Drag → Copy)` |
| **Top-Right** | `Emoji & Symbols` |
| **Bottom-Left** | `Sleep Display` |
| **Bottom-Right** | `Voice Dictation` |

<details>
<summary><strong>See all 16 supported corner actions</strong></summary>

- **Screenshots *(via native macOS `screencaptureui` — zero Screen Recording prompt)*:** `Screenshot (Drag → Copy)`, `Screenshot (Drag → Desktop)`, `Screenshot (Full → Copy)`, `Screenshot (Full → Desktop)`
- **Media & Audio:** `Mute / Unmute`, `Play / Pause`, `Next Track`, `Previous Track`
- **Quick Launch & System:** `Spotlight Search`, `Voice Dictation`, `Emoji & Symbols`, `Mission Control`, `Show Desktop`, `Lock Screen`, `Sleep Display`, `Toggle Dark Mode`

</details>

### Native Feel & Protection
- **Native 16-Segment macOS HUD (`MenuBarAgent`) + Fallback Overlay:** Posts `IOHIDPostEvent` HID keys synced 1:1 with macOS bars when Accessibility is granted, and automatically falls back to direct `DisplayServices` / `CoreAudio` / `CoreBrightness` + a frosted SwiftUI capsule HUD otherwise.
- **Always-On Cursor Freeze:** Installs a lightweight `.cghidEventTap` `CGEventTap` (active only while sliding) plus `CGWarpMouseCursorPosition` snap-back, guarded by a `0.8s` watchdog and exit cleanup.
- **Always-On Palm & Wrist Rejection:** Filters oversized edge contacts using `OpenMultitouchSupport` elliptical axis (`majorAxis`, `minorAxis`) and capacitance (`total`).
- **Force Touch Haptics & Launch at Login:** Subtle `NSHapticFeedbackManager` alignment pulses, `UserDefaults` persistence, and automatic first-launch login registration via `SMAppService.mainApp` (toggleable anytime).

---

## Requirements

- **macOS 15+** on an Apple Silicon MacBook with a built-in Force Touch trackpad
- *(Build from source only)* Xcode or Apple Command Line Tools (`Swift 6.2+`) and Python 3

---

## Install

### Option 1: Download Prebuilt App
1. Download **`EdgeControl-v1.0.0-macOS.zip`** from the [Releases](https://github.com/Niru-26016/EdgeControl/releases/latest) page.
2. Unzip and drag **`EdgeControl.app`** into **`/Applications`**.
3. Clear the macOS quarantine attribute *(required because this open-source release is ad-hoc signed rather than Apple Developer notarized)* and launch:

```bash
xattr -dr com.apple.quarantine /Applications/EdgeControl.app
open /Applications/EdgeControl.app
```

### Option 2: Build from Source

```bash
git clone https://github.com/Niru-26016/EdgeControl.git
cd EdgeControl
python3 package-app.py --release --install
open /Applications/EdgeControl.app
```

---

## Permissions & Privacy

EdgeControl runs **100% locally** with zero network calls or analytics. When you first open the menu bar popover, a **Setup Permissions** checklist walks you through any missing permissions and collapses automatically once granted:

1. **Accessibility** (**System Settings → Privacy & Security → Accessibility**): Required for native `MenuBarAgent` OSD bars, media keys, all 4 screenshot shortcuts, Spotlight Search, Voice Dictation, Emoji & Symbols, and the `CGEventTap` cursor freeze *(no Screen Recording permission is needed unless macOS screenshot hotkeys are disabled)*.
2. **Input Monitoring** (**System Settings → Privacy & Security → Input Monitoring**): Allows global trackpad touch event monitoring when prompted by macOS.
3. **Automation (`System Events`)** (**System Settings → Privacy & Security → Automation**): Used for Dark Mode toggle and the `Edit → Start Dictation…` fallback when double-press Dictation is disabled.

---

## Architecture

| File / Asset | Role |
|---|---|
| `Sources/EdgeControl/EdgeControlApp.swift` | SwiftUI `MenuBarExtra` popover with Setup Permissions, Edge/Corner pickers & Login toggle |
| `Sources/EdgeControl/EdgeControlModel.swift` | Trackpad gesture state machine, thresholds, and haptics |
| `Sources/EdgeControl/EdgeControlConfig.swift` | Persisted `EdgeAction`, `CornerAction`, and `EdgeControlSettings` store |
| `Sources/EdgeControl/AppServices.swift` | `SMAppService.mainApp` Launch at Login and macOS TCC permission checks/prompts |
| `Sources/EdgeControl/TouchFilter.swift` | Palm/wrist rejection (`majorAxis`/`minorAxis`/`total`) and 4-corner double-tap detection |
| `Sources/EdgeControl/CursorFreeze.swift` | `CGEventTap` pointer freeze with `CGWarpMouseCursorPosition` and fail-safes |
| `Sources/EdgeControl/ActionRouter.swift` | Dispatches edge adjustments and 16 corner actions |
| `Sources/EdgeControl/SystemOSD.swift` | `IOHIDPostEvent` driver for native macOS HUD bars and media keys |
| `Sources/EdgeControl/SystemShortcuts.swift` | `CGEvent` keyboard, screenshot, and Dictation synthesizer with `System Events` fallback |
| `Sources/EdgeControl/HUDOverlay.swift` | Frosted SwiftUI capsule fallback HUD (`NSPanel`) |
| `Sources/EdgeControl/DisplayBacklight.swift` | Dynamic `DisplayServices` wrapper for built-in display backlight |
| `Sources/EdgeControl/AudioOutput.swift` | `CoreAudio` default output scalar volume and mute controller |
| `Sources/EdgeControl/KeyboardBacklight.swift` | Dynamic `CoreBrightness` (`KeyboardBrightnessClient`) wrapper |
| `Assets/` | `AppIcon.icns`, `logo.png`, `demo.gif`, and `edgecontrol-launch.mp4` |
| `package-app.py` | Portable `.app` bundler, `.zip` packager, and ad-hoc code signer |

---

## Contributing

Issues, bug reports, and pull requests are welcome! To work on EdgeControl locally:

1. Fork and clone the repository.
2. Keep Swift files modular (`< 250` lines per file).
3. Build and test your local bundle with `python3 package-app.py --release --install`.

---

## License & Credits

- Released under the [MIT License](LICENSE).
- Global multitouch trackpad input powered by [Kyome22/OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) (MIT License).
