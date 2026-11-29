import AppKit
import Foundation
import Observation
import OpenMultitouchSupport

@MainActor
@Observable
final class EdgeControlModel {
    let settings = EdgeControlSettings()
    var isListening = false
    var hasSystemHUD = false
    var hasInputMonitoring = false
    var hasAutomation = false
    var launchAtLogin = false
    var status = "Waiting for trackpad input"
    var brightnessLevel = 0.5
    var volumeLevel = 0.5
    var backlightLevel = 0.5

    var allPermissionsGranted: Bool { hasSystemHUD && hasInputMonitoring && hasAutomation }

    private let manager = OMSManager.shared
    private let router = ActionRouter()
    private let services = AppServices()
    private let filter = TouchFilter()
    private let cursorFreeze = CursorFreeze()
    private var cornerDetector = CornerDoubleTapDetector()
    private var streamTask: Task<Void, Never>?
    private var activeTouchID: Int32?
    private var activeZone: EdgeZone?
    private var activeEdgeAction: EdgeAction = .none
    private var activeCorner: CornerPosition?
    private var maxTapTravel: Double = 0
    private var lastHapticValue: Double?
    private var lastHapticTime: TimeInterval = 0
    private var startX: Double = 0
    private var startY: Double = 0
    private var startTime: TimeInterval = 0
    private var lastX: Double = 0
    private var lastY: Double = 0
    private var sliding = false
    private var blockedUntilLift = false
    private var slideValue: Double = 0

    init() {
        if let err = services.registerLoginAtFirstLaunch() { status = err }
        startListening()
        refreshSystemLevels()
        if !hasSystemHUD {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.router.osd.requestAccessibilityPrompt()
            }
        }
    }

    func refreshSystemLevels() {
        if let b = router.display.currentLevel() { brightnessLevel = Double(b) }
        if let v = router.audio.currentLevel() { volumeLevel = Double(v) }
        if let k = router.keyboard.currentLevel() { backlightLevel = Double(k) }
        hasSystemHUD = services.isAccessibilityGranted
        hasInputMonitoring = services.isInputMonitoringGranted
        launchAtLogin = services.launchAtLoginEnabled
        services.checkAutomationPermission { [weak self] granted in self?.hasAutomation = granted }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if let err = services.setLaunchAtLogin(enabled) { status = err }
        launchAtLogin = services.launchAtLoginEnabled
    }

    func promptPermission(_ kind: AppPermissionKind) {
        services.requestPermission(kind) { [weak self] granted, message in
            self?.hasAutomation = granted
            if let message { self?.status = message }
        }
        refreshSystemLevels()
    }

    func startListening() {
        guard !isListening else { return }
        streamTask = Task { [weak self, manager] in
            for await touches in manager.touchDataStream {
                guard !Task.isCancelled else { break }
                self?.process(touches)
            }
        }
        isListening = manager.startListening()
        status = isListening ? "Slide an edge or double-tap a corner" : "Trackpad listener unavailable"
    }

    private func process(_ touches: [OMSTouchData]) {
        let active = touches.filter { $0.state == .touching || $0.state == .making }
        if active.isEmpty { handleRelease(); return }
        guard !blockedUntilLift else { return }
        guard active.count == 1, let touch = active.first else { cancelTouch(); return }

        let fx = touch.position.x, fy = touch.position.y
        let x = Double(fx), y = Double(fy)
        guard x.isFinite, y.isFinite, !filter.isPalm(touch) else { cancelTouch(); return }

        if activeTouchID == nil {
            let zone = filter.zone(x: fx, y: fy)
            let edgeAction = zone.map { settings.action(for: $0) } ?? .none
            let corner = cornerDetector.corner(x: fx, y: fy)
            let cornerAction = corner.map { settings.action(for: $0) } ?? .none
            guard edgeAction != .none || cornerAction != .none else { cancelTouch(); return }

            activeTouchID = touch.id
            activeZone = edgeAction != .none ? zone : nil
            activeEdgeAction = edgeAction
            activeCorner = cornerAction != .none ? corner : nil
            maxTapTravel = 0
            startX = x
            startY = y
            startTime = ProcessInfo.processInfo.systemUptime
            if activeZone != nil { cursorFreeze.captureStartPoint() }
            return
        }

        guard activeTouchID == touch.id else { cancelTouch(); return }
        maxTapTravel = max(maxTapTravel, hypot(x - startX, y - startY))
        guard let zone = activeZone else {
            if maxTapTravel >= 0.025 { cancelTouch() }
            return
        }
        guard filter.withinSlideBounds(zone: zone, x: fx, y: fy) else { cancelTouch(); return }

        if !sliding {
            let travel = zone == .top ? abs(x - startX) : abs(y - startY)
            guard travel >= 0.025, ProcessInfo.processInfo.systemUptime - startTime >= 0.10 else { return }
            guard let current = router.currentLevel(for: activeEdgeAction) else {
                status = "Could not read current level"
                cancelTouch()
                return
            }
            sliding = true
            slideValue = Double(current)
            lastX = x
            lastY = y
            cursorFreeze.freeze()
            hasSystemHUD = router.hasSystemHUD
            if hasSystemHUD {
                router.osd.beginGesture(currentValue: slideValue)
            } else {
                router.showFallbackHUD(action: activeEdgeAction, value: slideValue)
            }
            emitHaptic(for: slideValue)
            return
        }

        cursorFreeze.ping()
        let delta = zone == .top ? (x - lastX) : (y - lastY)
        guard abs(delta) >= 0.002 else { return }
        lastX = x
        lastY = y
        slideValue = min(1, max(0, slideValue + delta))
        applySlideStep()
    }

    private func applySlideStep() {
        emitHaptic(for: slideValue)
        hasSystemHUD = router.hasSystemHUD
        let result = router.apply(action: activeEdgeAction, value: slideValue, useSystemHUD: hasSystemHUD)
        status = result.status
        if hasSystemHUD {
            if result.postedSystemStep { scheduleLevelSync(for: activeEdgeAction) }
        } else {
            updateLevel(slideValue, for: activeEdgeAction)
        }
    }

    private func handleRelease() {
        cursorFreeze.unfreeze()
        let now = ProcessInfo.processInfo.systemUptime
        if !sliding && !blockedUntilLift && activeTouchID != nil, let corner = activeCorner {
            let mapped = settings.action(for: corner)
            if mapped != .none,
               cornerDetector.registerLift(corner: corner, now: now, duration: now - startTime, travel: maxTapTravel) {
                executeCorner(mapped)
            }
        } else if sliding {
            cornerDetector.reset()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.refreshSystemLevels() }
        }
        activeTouchID = nil
        activeZone = nil
        activeEdgeAction = .none
        activeCorner = nil
        maxTapTravel = 0
        lastHapticValue = nil
        sliding = false
        blockedUntilLift = false
        router.osd.reset()
    }

    private func cancelTouch() {
        blockedUntilLift = true
        cursorFreeze.unfreeze()
    }

    private func executeCorner(_ action: CornerAction) {
        hasSystemHUD = router.hasSystemHUD
        if settings.hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        let outcome = router.performCornerAction(action, useSystemHUD: hasSystemHUD) { [weak self] asyncStatus in
            self?.status = asyncStatus
        }
        status = outcome.status
        if outcome.syncVolume {
            scheduleLevelSync(for: .volume)
        } else if let direct = outcome.directVolume {
            volumeLevel = Double(direct)
        }
    }

    private func updateLevel(_ value: Double, for action: EdgeAction) {
        switch action {
        case .none: break
        case .brightness: brightnessLevel = value
        case .volume: volumeLevel = value
        case .keyboardBacklight: backlightLevel = value
        }
    }

    private func scheduleLevelSync(for action: EdgeAction) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self, let level = self.router.currentLevel(for: action) else { return }
            self.updateLevel(Double(level), for: action)
        }
    }

    private func emitHaptic(for value: Double) {
        guard value.isFinite else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let initial = lastHapticValue == nil
        guard initial || abs(value - (lastHapticValue ?? value)) >= 0.10 else { return }
        guard initial || now - lastHapticTime >= 0.08 else { return }
        lastHapticValue = value
        lastHapticTime = now
        guard settings.hapticsEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}
