import CoreAudio
import Foundation

/// Controls the system default output audio device volume and mute state via CoreAudio.
struct AudioOutput {
    func currentLevel() -> Float? {
        guard let device = activeOutputDevice() else { return nil }
        if readMute(on: device) == true { return 0 }
        var address = outputAddress(kAudioDevicePropertyVolumeScalar)
        var scalar: Float = 0
        var size = UInt32(MemoryLayout<Float>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &scalar) == noErr,
              scalar.isFinite else { return nil }
        return min(1, max(0, scalar))
    }

    func applyLevel(_ value: Float) {
        guard let device = activeOutputDevice() else { return }
        var scalar = min(1, max(0, value))
        var volAddr = outputAddress(kAudioDevicePropertyVolumeScalar)
        _ = AudioObjectSetPropertyData(device, &volAddr, 0, nil, UInt32(MemoryLayout<Float>.size), &scalar)

        var muteFlag: UInt32 = scalar <= 0.001 ? 1 : 0
        var muteAddr = outputAddress(kAudioDevicePropertyMute)
        _ = AudioObjectSetPropertyData(device, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &muteFlag)
    }

    @discardableResult
    func toggleMute() -> Float? {
        guard let device = activeOutputDevice(),
              let currentlyMuted = readMute(on: device) else { return nil }
        var nextFlag: UInt32 = currentlyMuted ? 0 : 1
        var muteAddr = outputAddress(kAudioDevicePropertyMute)
        guard AudioObjectSetPropertyData(device, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &nextFlag) == noErr else {
            return nil
        }
        return currentLevel()
    }

    private func activeOutputDevice() -> AudioObjectID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let err = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device)
        return (err == noErr && device != 0) ? device : nil
    }

    private func readMute(on device: AudioObjectID) -> Bool? {
        var addr = outputAddress(kAudioDevicePropertyMute)
        var flag: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &flag) == noErr else { return nil }
        return flag != 0
    }

    private func outputAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }
}
