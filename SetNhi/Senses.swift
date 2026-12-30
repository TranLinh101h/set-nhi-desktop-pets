import AppKit
import CoreAudio
import Network

/// Feeds Wits with what happens on the Mac. Nothing here needs a permission: whether there is a network,
/// whether some app records sound (never the sound), and which app is in front.
@MainActor
final class Senses: NSObject {
    let wits = Wits()
    /// Somebody is talking to the user: be quiet.
    private(set) var isInCall = false

    private let network = NWPathMonitor()
    private var pollAt = 0.0, callSince: Double?

    func start() {
        network.pathUpdateHandler = { [weak self] path in
            let isUp = path.status == .satisfied
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.wits.network(isUp: isUp) } }
        }
        network.start(queue: DispatchQueue(label: "network", qos: .utility))
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appCameForward), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    @objc private func appCameForward(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app.activationPolicy == .regular, let id = app.bundleIdentifier else { return }
        wits.came(forward: id)
    }

    /// Now and then is enough.
    func poll(now: Double) {
        guard now >= pollAt else { return }
        pollAt = now + 2
        let isRecording = Self.someoneListens()
        if isRecording, callSince == nil { callSince = now }
        if !isRecording, let since = callSince { callSince = nil; if isInCall { wits.hungUp(after: now - since) } }
        // An app that never lets go of the microphone is not a call.
        isInCall = callSince.map { now - $0 > 3 && now - $0 < 4 * 3_600 } ?? false
    }

    private static func ask<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ empty: T) -> T? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value = empty, size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) } == noErr ? value : nil
    }

    /// Whether any app has the microphone open.
    static func someoneListens() -> Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        if #available(macOS 14.4, *) {
            // App by app, because the system's own assistants may listen all the time.
            var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var size = UInt32(0)
            guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return false }
            var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
            guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &processes) == noErr else { return false }
            return processes.contains { process in
                guard ask(process, kAudioProcessPropertyIsRunningInput, UInt32(0)) == 1 else { return false }
                let name = ask(process, kAudioProcessPropertyBundleID, Unmanaged<CFString>?.none).flatMap { $0 }?.takeRetainedValue()
                let id = ((name as String?) ?? "").lowercased()
                return !["corespeech", "siri", "assistant", "dictation", "speech", "soundanalysis"].contains { id.contains($0) }
            }
        }
        guard let device = ask(system, kAudioHardwarePropertyDefaultInputDevice, AudioObjectID(0)), device != 0 else { return false }
        // A headset that is one device for both directions also runs while music plays.
        var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &size) == noErr, size == 0 else { return false }
        return ask(device, kAudioDevicePropertyDeviceIsRunningSomewhere, UInt32(0)) == 1
    }
}
