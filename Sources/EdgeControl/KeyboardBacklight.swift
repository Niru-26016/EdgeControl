import Foundation
import ObjectiveC

/// Reads and writes built-in keyboard backlight brightness via CoreBrightness.
@MainActor
final class KeyboardBacklight {
    private typealias GetFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private let client: AnyObject?
    private let getSel = NSSelectorFromString("brightnessForKeyboard:")
    private let setSel = NSSelectorFromString("setBrightness:forKeyboard:")
    private let getter: GetFn?
    private let setter: SetFn?
    private let keyboardID: UInt64

    init() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework"
        guard let bundle = Bundle(path: path),
              bundle.load(),
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            client = nil
            getter = nil
            setter = nil
            keyboardID = 1
            return
        }

        let instance = cls.init()
        client = instance
        let idsSel = NSSelectorFromString("copyKeyboardBacklightIDs")
        if instance.responds(to: idsSel),
           let ids = instance.perform(idsSel)?.takeRetainedValue() as? [NSNumber],
           let primary = ids.first {
            keyboardID = primary.uint64Value
        } else {
            keyboardID = 1
        }

        getter = class_getInstanceMethod(cls, getSel)
            .map { unsafeBitCast(method_getImplementation($0), to: GetFn.self) }
        setter = class_getInstanceMethod(cls, setSel)
            .map { unsafeBitCast(method_getImplementation($0), to: SetFn.self) }
    }

    func currentLevel() -> Float? {
        guard let client, let getter else { return nil }
        let value = getter(client, getSel, keyboardID)
        guard value.isFinite, value >= 0 else { return nil }
        return min(1, max(0, value))
    }

    @discardableResult
    func applyLevel(_ value: Float) -> Bool {
        guard let client, let setter else { return false }
        return setter(client, setSel, min(1, max(0, value)), keyboardID)
    }
}
