import ApplicationServices
import CoreGraphics
import Foundation

enum ScreenshotMode {
    case fullDesktop, fullCopy, dragDesktop, dragCopy

    var spec: (hotkeyID: String, defaultKey: CGKeyCode, defaultFlags: CGEventFlags, label: String) {
        switch self {
        case .fullDesktop: ("28", 20, [.maskCommand, .maskShift], "Screenshot (Full → Desktop)")
        case .fullCopy: ("29", 20, [.maskCommand, .maskControl, .maskShift], "Screenshot (Full → Copy)")
        case .dragDesktop: ("30", 21, [.maskCommand, .maskShift], "Screenshot (Drag → Desktop)")
        case .dragCopy: ("31", 21, [.maskCommand, .maskControl, .maskShift], "Screenshot (Drag → Copy)")
        }
    }
}

/// Dispatches keyboard, Dictation, Emoji, Screenshot, and System Events shortcuts via `CGEvent`
/// (Accessibility) with AppleEvents / CLI fallback and surfaced error status.
@MainActor
final class SystemShortcuts {
    private enum DictationTrigger {
        case modifierDoubleTap(keyCode: CGKeyCode, flag: CGEventFlags)
        case standardKey(keyCode: CGKeyCode, flags: CGEventFlags)
        case editMenuFallback
    }

    private let modifierMappings: [(mask: Int, keyCode: CGKeyCode, flag: CGEventFlags)] = [
        (262_144, 59, .maskControl),
        (8_388_608, 63, .maskSecondaryFn),
        (524_288, 58, .maskAlternate),
        (1_048_576, 55, .maskCommand),
        (131_072, 56, .maskShift)
    ]

    func triggerScreenshot(
        _ mode: ScreenshotMode,
        isTrusted: Bool,
        requestAccessibility: () -> Void,
        fallbackProcess: () -> Void
    ) -> String {
        let info = mode.spec
        if let entry = symbolicHotkeyEntry(info.hotkeyID), (entry["enabled"] as? Bool) == false {
            fallbackProcess()
            return info.label
        }
        guard isTrusted else {
            requestAccessibility()
            return "Enable Accessibility for Screenshots"
        }
        let shortcut = standardHotkey(id: info.hotkeyID) ?? (info.defaultKey, info.defaultFlags)
        postKeyShortcut(keyCode: shortcut.keyCode, flags: shortcut.flags)
        return info.label
    }

    func triggerSpotlight(isTrusted: Bool, requestAccessibility: () -> Void) -> String {
        guard isTrusted else {
            requestAccessibility()
            return "Enable Accessibility for Spotlight"
        }
        let shortcut = standardHotkey(id: "64") ?? (49, .maskCommand)
        postKeyShortcut(keyCode: shortcut.keyCode, flags: shortcut.flags)
        return "Spotlight Search"
    }

    func triggerEmojiPicker(isTrusted: Bool, requestAccessibility: () -> Void) -> String {
        guard isTrusted else {
            requestAccessibility()
            return "Enable Accessibility for Emoji & Symbols"
        }
        postKeyShortcut(keyCode: 49, flags: [.maskCommand, .maskControl])
        return "Emoji & Symbols"
    }

    func triggerDictation(
        isTrusted: Bool,
        requestAccessibility: () -> Void,
        onStatus: (@MainActor @Sendable (String) -> Void)?
    ) -> String {
        switch dictationTrigger() {
        case let .modifierDoubleTap(keyCode, flag):
            guard isTrusted else {
                requestAccessibility()
                return "Enable Accessibility for Voice Dictation"
            }
            postModifierDoubleTap(keyCode: keyCode, flag: flag)
            return "Voice Dictation"

        case let .standardKey(keyCode, flags):
            guard isTrusted else {
                requestAccessibility()
                return "Enable Accessibility for Voice Dictation"
            }
            postKeyShortcut(keyCode: keyCode, flags: flags)
            return "Voice Dictation"

        case .editMenuFallback:
            let script = """
            tell application "System Events"
                set frontApp to first process whose frontmost is true
                try
                    click menu item "Start Dictation…" of menu "Edit" of menu bar 1 of frontApp
                on error
                    click menu item "Stop Dictation" of menu "Edit" of menu bar 1 of frontApp
                end try
            end tell
            """
            runSystemEventsScript(
                script,
                notFoundStatus: "Enable Dictation shortcut in System Settings",
                onStatus: onStatus
            )
            return "Voice Dictation"
        }
    }

    func toggleDarkMode(onStatus: (@MainActor @Sendable (String) -> Void)?) -> String {
        runSystemEventsScript(
            "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode",
            onStatus: onStatus
        )
        return "Toggled Dark Mode"
    }

    func runSystemEventsScript(
        _ source: String,
        notFoundStatus: String? = nil,
        onStatus: (@MainActor @Sendable (String) -> Void)? = nil
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.systemevents")
            let authStatus = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, true)
            guard authStatus == noErr else {
                Task { @MainActor in onStatus?("Allow Automation (System Events) in System Settings") }
                return
            }

            var error: NSDictionary?
            _ = NSAppleScript(source: source)?.executeAndReturnError(&error)
            guard let error else { return }

            let code = (error[NSAppleScript.errorNumber] as? NSNumber)?.intValue
            let message: String
            if code == -1743 {
                message = "Allow Automation (System Events) in System Settings"
            } else if code == -1728, let notFoundStatus {
                message = notFoundStatus
            } else {
                message = (error[NSAppleScript.errorMessage] as? String) ?? "System Events action failed"
            }
            Task { @MainActor in onStatus?(message) }
        }
    }

    private func dictationTrigger() -> DictationTrigger {
        guard let entry = symbolicHotkeyEntry("164"),
              (entry["enabled"] as? Bool) == true,
              let value = entry["value"] as? [String: Any],
              let type = value["type"] as? String,
              let params = value["parameters"] as? [NSNumber] else {
            return .editMenuFallback
        }

        if type == "modifier", let mask = params.first?.intValue {
            if let match = modifierMappings.first(where: { (mask & $0.mask) != 0 }) {
                return .modifierDoubleTap(keyCode: match.keyCode, flag: match.flag)
            }
        } else if type == "standard", params.count >= 3, params[1].intValue != 65535 {
            return .standardKey(keyCode: CGKeyCode(params[1].intValue), flags: cgFlags(from: params[2].intValue))
        }
        return .editMenuFallback
    }

    private func standardHotkey(id: String) -> (keyCode: CGKeyCode, flags: CGEventFlags)? {
        guard let entry = symbolicHotkeyEntry(id),
              (entry["enabled"] as? Bool) == true,
              let value = entry["value"] as? [String: Any],
              (value["type"] as? String) == "standard",
              let params = value["parameters"] as? [NSNumber],
              params.count >= 3,
              params[1].intValue != 65535 else {
            return nil
        }
        return (CGKeyCode(params[1].intValue), cgFlags(from: params[2].intValue))
    }

    private func symbolicHotkeyEntry(_ id: String) -> [String: Any]? {
        guard let domain = UserDefaults.standard.persistentDomain(forName: "com.apple.symbolichotkeys"),
              let hotkeys = domain["AppleSymbolicHotKeys"] as? [String: Any] else {
            return nil
        }
        return hotkeys[id] as? [String: Any]
    }

    private func cgFlags(from mask: Int) -> CGEventFlags {
        var flags: CGEventFlags = []
        for entry in modifierMappings where (mask & entry.mask) != 0 {
            flags.insert(entry.flag)
        }
        return flags
    }

    private func postKeyShortcut(keyCode: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .privateState)
        guard let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func postModifierDoubleTap(keyCode: CGKeyCode, flag: CGEventFlags) {
        let rawFlag = flag.rawValue
        DispatchQueue.global(qos: .userInitiated).async {
            let src = CGEventSource(stateID: .privateState)
            let send: (Bool) -> Void = { isDown in
                guard let ev = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: isDown) else { return }
                ev.type = .flagsChanged
                ev.flags = isDown ? CGEventFlags(rawValue: rawFlag) : []
                ev.post(tap: .cghidEventTap)
            }
            for tapIndex in 0..<2 {
                send(true)
                Thread.sleep(forTimeInterval: 0.03)
                send(false)
                if tapIndex == 0 { Thread.sleep(forTimeInterval: 0.08) }
            }
        }
    }
}
