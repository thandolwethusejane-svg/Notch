import AppKit
import Combine
import CoreAudio
import IOKit
import IOKit.graphics

// MARK: - Brightness helpers (Apple's DisplayServices, with an IOKit fallback)

private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

private let displayServices = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
                                     RTLD_LAZY)

private let displayServicesGet: GetBrightnessFn? = {
    guard let handle = displayServices, let symbol = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
    return unsafeBitCast(symbol, to: GetBrightnessFn.self)
}()

private let displayServicesSet: SetBrightnessFn? = {
    guard let handle = displayServices, let symbol = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
    return unsafeBitCast(symbol, to: SetBrightnessFn.self)
}()

private func readBrightness() -> Float? {
    var value: Float = 0
    if let get = displayServicesGet, get(CGMainDisplayID(), &value) == 0 {
        return value
    }
    // Fallback for older Macs
    var result: Float?
    forEachDisplayService { service in
        var v: Float = 0
        if IODisplayGetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, &v) == kIOReturnSuccess {
            result = v
            return true
        }
        return false
    }
    return result
}

private func writeBrightness(_ value: Float) {
    if let set = displayServicesSet, set(CGMainDisplayID(), value) == 0 {
        return
    }
    forEachDisplayService { service in
        IODisplaySetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, value) == kIOReturnSuccess
    }
}

/// Calls `body` for each display until it returns true.
private func forEachDisplayService(_ body: (io_service_t) -> Bool) {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(0, IOServiceMatching("IODisplayConnect"), &iterator) == KERN_SUCCESS else { return }
    defer { IOObjectRelease(iterator) }

    var service = IOIteratorNext(iterator)
    while service != 0 {
        let done = body(service)
        IOObjectRelease(service)
        if done { break }
        service = IOIteratorNext(iterator)
    }
}

// MARK: - Volume helpers (CoreAudio)

private func defaultOutputDevice() -> AudioDeviceID? {
    var device = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                             mScope: kAudioObjectPropertyScopeGlobal,
                                             mElement: 0)
    let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
    return (status == noErr && device != 0) ? device : nil
}

private func volumeAddress() -> AudioObjectPropertyAddress {
    // 'vmvc' = the "virtual main volume" the system volume keys control
    AudioObjectPropertyAddress(mSelector: 0x766D7663,
                               mScope: kAudioDevicePropertyScopeOutput,
                               mElement: 0)
}

private func readVolume() -> Float? {
    guard let device = defaultOutputDevice() else { return nil }
    var address = volumeAddress()
    guard AudioObjectHasProperty(device, &address) else { return nil }
    var value = Float32(0)
    var size = UInt32(MemoryLayout<Float32>.size)
    guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
    return value
}

private func writeVolume(_ value: Float) {
    guard let device = defaultOutputDevice() else { return }
    var address = volumeAddress()
    var v = Float32(value)
    AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
}

// MARK: - Controller

/// Reads and sets the system volume and screen brightness.
final class ControlsController: ObservableObject {
    @Published private(set) var volume: Float = 0
    @Published private(set) var brightness: Float = 0
    @Published private(set) var hasVolume = false
    @Published private(set) var hasBrightness = false

    private var volumeDragging = false
    private var brightnessDragging = false
    private var timer: Timer?

    init() {
        refresh()
        // Keeps the sliders in step when you use the keyboard keys
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit {
        timer?.invalidate()
    }

    func refresh() {
        if !volumeDragging {
            if let v = readVolume() {
                if !hasVolume { hasVolume = true }
                if abs(v - volume) > 0.005 { volume = v }
            } else if hasVolume {
                hasVolume = false
            }
        }
        if !brightnessDragging {
            if let b = readBrightness() {
                if !hasBrightness { hasBrightness = true }
                if abs(b - brightness) > 0.005 { brightness = b }
            } else if hasBrightness {
                hasBrightness = false
            }
        }
    }

    func setVolume(_ value: Float) {
        let v = min(max(value, 0), 1)
        volume = v
        writeVolume(v)
    }

    func setBrightness(_ value: Float) {
        let b = min(max(value, 0.02), 1)    // never fully black
        brightness = b
        writeBrightness(b)
    }

    func setVolumeDragging(_ dragging: Bool) {
        volumeDragging = dragging
    }

    func setBrightnessDragging(_ dragging: Bool) {
        brightnessDragging = dragging
    }
}
