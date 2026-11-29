import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ServiceManagement

enum AppPermissionKind {
    case accessibility
    case inputMonitoring
    case automation
}

/// Manages Launch at Login (`SMAppService.mainApp`) and macOS TCC permission checks/prompts.
@MainActor
final class AppServices {
    private let loginConfiguredKey = "edgecontrol.settings.loginConfigured"
    private let systemEventsBundleID = "com.apple.systemevents"

    var isAccessibilityGranted: Bool { AXIsProcessTrusted() }
    var isInputMonitoringGranted: Bool { CGPreflightListenEventAccess() }
    var launchAtLoginEnabled: Bool { SMAppService.mainApp.status == .enabled }

    func registerLoginAtFirstLaunch() -> String? {
        guard !UserDefaults.standard.bool(forKey: loginConfiguredKey) else { return nil }
        UserDefaults.standard.set(true, forKey: loginConfiguredKey)
        return setLaunchAtLogin(true)
    }

    func setLaunchAtLogin(_ enabled: Bool) -> String? {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return "Allow EdgeControl in System Settings → Login Items"
        }
    }

    func checkAutomationPermission(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        let bundleID = systemEventsBundleID
        DispatchQueue.global(qos: .userInitiated).async {
            let status = Self.probeSystemEventsPermission(bundleID: bundleID, askUser: false)
            Task { @MainActor in completion(status == noErr) }
        }
    }

    func requestPermission(
        _ kind: AppPermissionKind,
        onAutomationResult: (@MainActor @Sendable (Bool, String?) -> Void)? = nil
    ) {
        switch kind {
        case .accessibility:
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            openPrivacyPane("Privacy_Accessibility")
        case .inputMonitoring:
            _ = CGRequestListenEventAccess()
            openPrivacyPane("Privacy_ListenEvent")
        case .automation:
            let bundleID = systemEventsBundleID
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let status = Self.probeSystemEventsPermission(bundleID: bundleID, askUser: true)
                let granted = (status == noErr)
                let message: String? = granted ? nil : "Allow System Events in System Settings → Automation"
                Task { @MainActor [weak self] in
                    onAutomationResult?(granted, message)
                    if !granted { self?.openPrivacyPane("Privacy_Automation") }
                }
            }
        }
    }

    private func openPrivacyPane(_ anchor: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else { return }
        NSWorkspace.shared.open(url)
    }

    nonisolated private static func probeSystemEventsPermission(bundleID: String, askUser: Bool) -> OSStatus {
        ensureSystemEventsRunning(bundleID: bundleID)
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, askUser)
    }

    nonisolated private static func ensureSystemEventsRunning(bundleID: String) {
        if !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = ["-g", "-b", bundleID]
        try? task.run()
        task.waitUntilExit()
    }
}
