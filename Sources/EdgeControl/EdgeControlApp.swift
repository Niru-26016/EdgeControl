import AppKit
import SwiftUI

@main
struct EdgeControlApp: App {
    private let model = EdgeControlModel()

    var body: some Scene {
        MenuBarExtra {
            EdgeControlMenu(model: model)
        } label: {
            Image(nsImage: makeMenuBarIcon())
                .accessibilityLabel("EdgeControl")
        }
        .menuBarExtraStyle(.window)
    }
}

private func makeMenuBarIcon() -> NSImage {
    let size = NSSize(width: 18, height: 15)
    let img = NSImage(size: size, flipped: false) { rect in
        NSColor.black.setStroke()
        NSColor.black.setFill()
        let pad = rect.insetBy(dx: 1.5, dy: 1.5)
        let outline = NSBezierPath(roundedRect: pad, xRadius: 2.5, yRadius: 2.5)
        outline.lineWidth = 1.35
        outline.stroke()
        for bar in [
            NSRect(x: 5.5, y: 10.6, width: 7.0, height: 1.4),
            NSRect(x: 3.1, y: 3.8, width: 1.4, height: 5.5),
            NSRect(x: 13.5, y: 3.8, width: 1.4, height: 5.5),
        ] {
            NSBezierPath(roundedRect: bar, xRadius: 0.7, yRadius: 0.7).fill()
        }
        return true
    }
    img.isTemplate = true
    return img
}

private func loadPopoverLogo() -> NSImage? {
    guard let url = Bundle.main.url(forResource: "logo", withExtension: "png") else { return nil }
    return NSImage(contentsOf: url)
}

struct EdgeControlMenu: View {
    @Bindable var model: EdgeControlModel
    @Bindable var settings: EdgeControlSettings

    init(model: EdgeControlModel) {
        self.model = model
        self.settings = model.settings
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let logo = loadPopoverLogo() {
                    Image(nsImage: logo)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "slider.vertical.3")
                }
                Text("EdgeControl").font(.headline)
                Spacer()
                Circle().fill(model.isListening ? .green : .secondary).frame(width: 8, height: 8)
            }

            Text(model.status).font(.caption).foregroundStyle(.secondary)

            if !model.allPermissionsGranted {
                PermissionsCard(model: model)
            }

            Divider()
            Text("Edge Sliders").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            EdgePickerRow(label: "Left edge", selection: $settings.leftEdgeAction, pct: levelPercent(for: settings.leftEdgeAction))
            EdgePickerRow(label: "Top edge", selection: $settings.topEdgeAction, pct: levelPercent(for: settings.topEdgeAction))
            EdgePickerRow(label: "Right edge", selection: $settings.rightEdgeAction, pct: levelPercent(for: settings.rightEdgeAction))

            Divider()
            Text("Corner Double-Tap").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            CornerPickerRow(label: "Top-left", selection: $settings.topLeftAction)
            CornerPickerRow(label: "Top-right", selection: $settings.topRightAction)
            CornerPickerRow(label: "Bottom-left", selection: $settings.bottomLeftAction)
            CornerPickerRow(label: "Bottom-right", selection: $settings.bottomRightAction)

            Divider()
            Toggle("Launch at login", isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            ))
            .font(.caption)
            Toggle("Haptic feedback", isOn: $settings.hapticsEnabled)
                .font(.caption)
            HStack {
                Text("Palm rejection & cursor freeze on")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .font(.caption2)
        }
        .padding(14)
        .frame(width: 330)
        .onAppear {
            model.refreshSystemLevels()
        }
    }

    private func levelPercent(for action: EdgeAction) -> String? {
        let level: Double? = switch action {
        case .none: nil
        case .brightness: model.brightnessLevel
        case .volume: model.volumeLevel
        case .keyboardBacklight: model.backlightLevel
        }
        return level.map { "\(Int(($0 * 100).rounded()))%" }
    }
}

private struct EdgePickerRow: View {
    let label: String
    @Binding var selection: EdgeAction
    let pct: String?

    var body: some View {
        HStack {
            Text(label).font(.caption)
            if let pct {
                Text(pct).font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Picker("", selection: $selection) {
                ForEach(EdgeAction.allCases) { action in
                    Text(action.rawValue).tag(action)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 122)
        }
    }
}

private struct CornerPickerRow: View {
    let label: String
    @Binding var selection: CornerAction

    var body: some View {
        HStack {
            Text(label).font(.caption)
            Spacer()
            Picker("", selection: $selection) {
                ForEach(CornerAction.allCases) { action in
                    Text(action.rawValue).tag(action)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 192)
        }
    }
}


private struct PermissionsCard: View {
    var model: EdgeControlModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Setup Permissions")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            PermissionRow(title: "Accessibility", detail: "HUD, cursor freeze & shortcuts", granted: model.hasSystemHUD) {
                model.promptPermission(.accessibility)
            }
            PermissionRow(title: "Input Monitoring", detail: "Trackpad edge detection", granted: model.hasInputMonitoring) {
                model.promptPermission(.inputMonitoring)
            }
            PermissionRow(title: "Automation", detail: "Dark Mode & Dictation fallback", granted: model.hasAutomation) {
                model.promptPermission(.automation)
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? .green : .orange)
                .font(.caption)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.weight(.medium))
                Text(detail).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button("Allow…", action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
            }
        }
    }
}
