import CoreGraphics
import Darwin
import Foundation

/// Reads and writes built-in Apple Silicon display backlight levels via DisplayServices.
final class DisplayBacklight {
    private typealias GetFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (UInt32, Float) -> Int32

    private let library: UnsafeMutableRawPointer?
    private let getter: GetFn?
    private let setter: SetFn?

    init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        library = dlopen(path, RTLD_LAZY)
        getter = library.flatMap { dlsym($0, "DisplayServicesGetBrightness") }
            .map { unsafeBitCast($0, to: GetFn.self) }
        setter = library.flatMap { dlsym($0, "DisplayServicesSetBrightness") }
            .map { unsafeBitCast($0, to: SetFn.self) }
    }

    deinit {
        if let library { dlclose(library) }
    }

    func currentLevel() -> Float? {
        guard let getter else { return nil }
        var level: Float = 0
        guard getter(CGMainDisplayID(), &level) == 0, level.isFinite else { return nil }
        return min(1, max(0, level))
    }

    @discardableResult
    func applyLevel(_ value: Float) -> Bool {
        guard let setter else { return false }
        return setter(CGMainDisplayID(), min(1, max(0, value))) == 0
    }
}
