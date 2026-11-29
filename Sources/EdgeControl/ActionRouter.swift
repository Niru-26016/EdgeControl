import Darwin
import Foundation

/// Dispatches edge adjustments (`EdgeAction`) and corner actions (`CornerAction`)
/// to either native macOS HUDs (`SystemOSD`) or direct hardware/system helpers.
@MainActor
final class ActionRouter {
    let display = DisplayBacklight()
    let audio = AudioOutput()
    let keyboard = KeyboardBacklight()
    let osd = SystemOSD()
    let hud = HUDOverlay()
    private let shortcuts = SystemShortcuts()

    private typealias CoreDockNotify = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Void
    private typealias LockScreenFn = @convention(c) () -> Int32

    var hasSystemHUD: Bool { osd.isTrusted }

    func currentLevel(for action: EdgeAction) -> Float? {
        switch action {
        case .none: return nil
        case .brightness: return display.currentLevel()
        case .volume: return audio.currentLevel()
        case .keyboardBacklight: return keyboard.currentLevel()
        }
    }

    func showFallbackHUD(action: EdgeAction, value: Double) {
        switch action {
        case .none: break
        case .brightness: hud.showBrightness(value)
        case .volume: hud.showVolume(value)
        case .keyboardBacklight: hud.showKeyboardBrightness(value)
        }
    }

    func apply(action: EdgeAction, value: Double, useSystemHUD: Bool) -> (postedSystemStep: Bool, status: String) {
        if useSystemHUD {
            let posted: Bool
            switch action {
            case .none: posted = false
            case .brightness: posted = osd.updateBrightness(to: value)
            case .volume: posted = osd.updateVolume(to: value)
            case .keyboardBacklight: posted = osd.updateKeyboardBrightness(to: value)
            }
            return (posted, statusText(for: action))
        }

        switch action {
        case .none: break
        case .brightness: _ = display.applyLevel(Float(value))
        case .volume: audio.applyLevel(Float(value))
        case .keyboardBacklight: _ = keyboard.applyLevel(Float(value))
        }
        showFallbackHUD(action: action, value: value)
        return (false, statusText(for: action))
    }

    func performCornerAction(
        _ action: CornerAction,
        useSystemHUD: Bool,
        onStatus: (@MainActor @Sendable (String) -> Void)? = nil
    ) -> (syncVolume: Bool, directVolume: Float?, status: String) {
        switch action {
        case .none:
            return (false, nil, "Slide an edge or double-tap a corner")
        case .mute:
            if useSystemHUD, osd.toggleMute() { return (true, nil, "Toggled mute") }
            if let level = audio.toggleMute() {
                hud.showVolume(Double(level))
                return (false, level, level == 0 ? "Muted" : "Unmuted")
            }
            return (false, nil, "Mute unavailable")
        case .playPause:
            return (false, nil, osd.playPause() ? "Play / Pause" : "Enable Accessibility for media keys")
        case .nextTrack:
            return (false, nil, osd.nextTrack() ? "Next track" : "Enable Accessibility for media keys")
        case .previousTrack:
            return (false, nil, osd.previousTrack() ? "Previous track" : "Enable Accessibility for media keys")
        case .screenshotDragCopy:
            return (false, nil, shortcuts.triggerScreenshot(.dragCopy, isTrusted: osd.isTrusted, requestAccessibility: osd.requestAccessibilityPrompt) {
                runDetached("/usr/sbin/screencapture", args: ["-i", "-c"])
            })
        case .screenshotDragDesktop:
            return (false, nil, shortcuts.triggerScreenshot(.dragDesktop, isTrusted: osd.isTrusted, requestAccessibility: osd.requestAccessibilityPrompt) {
                runDetached("/usr/sbin/screencapture", args: ["-i", Self.desktopScreenshotPath()])
            })
        case .screenshotFullCopy:
            return (false, nil, shortcuts.triggerScreenshot(.fullCopy, isTrusted: osd.isTrusted, requestAccessibility: osd.requestAccessibilityPrompt) {
                runDetached("/usr/sbin/screencapture", args: ["-c"])
            })
        case .screenshotFullDesktop:
            return (false, nil, shortcuts.triggerScreenshot(.fullDesktop, isTrusted: osd.isTrusted, requestAccessibility: osd.requestAccessibilityPrompt) {
                runDetached("/usr/sbin/screencapture", args: [Self.desktopScreenshotPath()])
            })
        case .spotlight:
            return (false, nil, shortcuts.triggerSpotlight(isTrusted: osd.isTrusted, requestAccessibility: osd.requestAccessibilityPrompt))
        case .dictation:
            return (false, nil, shortcuts.triggerDictation(isTrusted: osd.isTrusted, requestAccessibility: osd.requestAccessibilityPrompt, onStatus: onStatus))
        case .emojiPicker:
            return (false, nil, shortcuts.triggerEmojiPicker(isTrusted: osd.isTrusted, requestAccessibility: osd.requestAccessibilityPrompt))
        case .missionControl:
            sendDockNotification("com.apple.expose.awake")
            return (false, nil, "Mission Control")
        case .showDesktop:
            sendDockNotification("com.apple.showdesktop.awake")
            return (false, nil, "Show Desktop")
        case .lockScreen:
            lockScreen()
            return (false, nil, "Locked screen")
        case .sleepDisplay:
            runDetached("/usr/bin/pmset", args: ["displaysleepnow"])
            return (false, nil, "Sleeping display")
        case .toggleDarkMode:
            return (false, nil, shortcuts.toggleDarkMode(onStatus: onStatus))
        }
    }

    static func desktopScreenshotPath(date: Date = Date()) -> String {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return desktop.appendingPathComponent("Screenshot \(fmt.string(from: date)).png").path
    }

    private func statusText(for action: EdgeAction) -> String {
        switch action {
        case .none: return "Slide an edge or double-tap a corner"
        case .brightness: return "Adjusting brightness"
        case .volume: return "Adjusting sound"
        case .keyboardBacklight: return "Adjusting backlight"
        }
    }

    private func sendDockNotification(_ name: String) {
        guard let h = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY) else { return }
        defer { dlclose(h) }
        guard let sym = dlsym(h, "CoreDockSendNotification") else { return }
        let fn = unsafeBitCast(sym, to: CoreDockNotify.self)
        fn(name as CFString, nil)
    }

    private func lockScreen() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY) else { return }
        defer { dlclose(h) }
        guard let sym = dlsym(h, "SACLockScreenImmediate") else { return }
        let fn = unsafeBitCast(sym, to: LockScreenFn.self)
        _ = fn()
    }

    private func runDetached(_ path: String, args: [String]) {
        DispatchQueue.global(qos: .userInitiated).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: path)
            task.arguments = args
            try? task.run()
        }
    }
}
