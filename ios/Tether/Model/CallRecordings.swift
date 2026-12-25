import AVFoundation
import Combine
import Foundation
import TetherCore
import UIKit

/// SimBridge: a recorded call, kept on this iPhone only.
struct CallRecording: Codable, Identifiable, Equatable {
    var id: String
    var number: String
    var name: String?
    /// When the recording began.
    var date: Date
    var seconds: Double
    /// Its file in the recordings folder: raw (.caf) while it is being made, .m4a afterwards.
    var file: String
}

/// Takes both sides from the call's audio and writes them to a file. Raw while the call runs, so a recording is never
/// lost when iOS ends the app in the middle of it; `CallRecordings` makes the small file of it afterwards.
final class CallRecorder: @unchecked Sendable {
    static let rate = 16000
    private let q = DispatchQueue(label: "tether.recorder")
    private var file: AVAudioFile?
    private var mix = RecordingMix(rate: CallRecorder.rate)
    private(set) var failed = false

    init(_ url: URL) throws {
        file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Double(Self.rate), AVNumberOfChannelsKey: 1,
                                                           AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false],
                               commonFormat: .pcmFormatInt16, interleaved: true)
    }

    func near(_ pcm: [Int16], rate: Int) { q.async { self.write(self.mix.add(near: pcm, rate: rate)) } }
    func far(_ pcm: [Int16], rate: Int) { q.async { self.write(self.mix.add(far: pcm, rate: rate)) } }

    /// Writes the rest and closes the file.
    func finish() { q.sync { write(mix.finish()); file = nil } }

    private func write(_ pcm: [Int16]) {
        guard !pcm.isEmpty, let file, let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(pcm.count)) else { return }
        buf.frameLength = AVAudioFrameCount(pcm.count)
        pcm.withUnsafeBufferPointer { buf.int16ChannelData![0].update(from: $0.baseAddress!, count: pcm.count) }
        do { try file.write(from: buf) } catch { failed = true; NSLog("[rec] write: %@", "\(error)") }
    }
}

/// The recorded calls: their files, their list, and the one being recorded now.
@MainActor
final class CallRecordings: ObservableObject {
    static let shared = CallRecordings(dir: AppModel.demoMode || AppModel.runningTests
        ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("recordings"))

    @Published private(set) var all: [CallRecording] = []
    /// The recording that runs, and the call it is of.
    @Published private(set) var current: (call: UUID, recording: CallRecording)?
    private var recorder: CallRecorder?
    private let dir: URL
    private var list: URL { dir.appendingPathComponent("recordings.json") }

    init(dir: URL) {
        self.dir = dir
        if let d = try? Data(contentsOf: list), let l = try? JSONDecoder().decode([CallRecording].self, from: d) { all = l }
    }

    func url(_ r: CallRecording) -> URL { dir.appendingPathComponent(r.file) }

    func of(_ numbers: [String]) -> [CallRecording] {
        let keys = Set(numbers.map(PhoneNumber.matchKey)).subtracting([""])
        return all.filter { keys.contains(PhoneNumber.matchKey($0.number)) && $0.id != current?.recording.id }
    }

    var done: [CallRecording] { all.filter { $0.id != current?.recording.id } }

    /// The recorder of a new recording for this call; nil when the file cannot be made (no space).
    func start(call: UUID, number: String, name: String?) -> CallRecorder? {
        stop()
        let id = UUID().uuidString
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        let r = CallRecording(id: id, number: number, name: name, date: Date(), seconds: 0, file: id + ".caf")
        guard let made = try? CallRecorder(url(r)) else { return nil }
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url(r).path)
        recorder = made
        all.insert(r, at: 0); current = (call, r)
        save()
        return made
    }

    /// Ends the running recording; `done` gets what was saved (nil: nothing usable).
    func stop(_ done: ((CallRecording?) -> Void)? = nil) {
        guard let c = current else { done?(nil); return }
        recorder?.finish(); recorder = nil; current = nil
        shrink(c.recording, done)
    }

    /// Recordings that iOS cut off by ending the app: their raw files are finished now.
    func finishOld() { for r in all where r.file.hasSuffix(".caf") && r.id != current?.recording.id { shrink(r, nil) } }

    private func shrink(_ r: CallRecording, _ done: ((CallRecording?) -> Void)?) {
        let raw = url(r), small = dir.appendingPathComponent(r.id + ".m4a")
        let task = UIApplication.shared.beginBackgroundTask(withName: "recording")
        Task.detached(priority: .userInitiated) {
            let seconds = try? Self.convert(raw, to: small)
            await MainActor.run {
                if let i = self.all.firstIndex(where: { $0.id == r.id }) {
                    if let seconds, seconds >= 0.5 {
                        self.all[i].seconds = seconds; self.all[i].file = small.lastPathComponent
                        try? FileManager.default.removeItem(at: raw)
                    } else if seconds != nil {   // nothing on it
                        self.all.remove(at: i)
                        try? FileManager.default.removeItem(at: raw); try? FileManager.default.removeItem(at: small)
                    }
                    self.save()
                    done?(self.all.first { $0.id == r.id })
                }
                if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
            }
        }
    }

    /// Raw to AAC (about 15 MB an hour instead of 115); returns the length in seconds.
    nonisolated static func convert(_ raw: URL, to small: URL) throws -> Double {
        let from = try AVAudioFile(forReading: raw)
        let rate = from.processingFormat.sampleRate
        try? FileManager.default.removeItem(at: small)
        let to = try AVAudioFile(forWriting: small, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
                                                               AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
        guard let buf = AVAudioPCMBuffer(pcmFormat: from.processingFormat, frameCapacity: 16384) else { return 0 }
        while from.framePosition < from.length {
            try from.read(into: buf)
            if buf.frameLength == 0 { break }
            try to.write(from: buf)
        }
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: small.path)
        return Double(from.length) / rate
    }

    func delete(_ ids: Set<String>) {
        for r in all where ids.contains(r.id) && r.id != current?.recording.id { try? FileManager.default.removeItem(at: url(r)) }
        all.removeAll { ids.contains($0.id) && $0.id != current?.recording.id }
        save()
    }

    private func save() {
        if let d = try? JSONEncoder().encode(all) { try? d.write(to: list, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }
}

/// Plays one recording at a time, on the speaker; never during a call.
@MainActor
final class RecordingPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = RecordingPlayer()
    @Published private(set) var id: String?
    @Published private(set) var playing = false
    @Published var at: Double = 0
    private var player: AVAudioPlayer?
    private var ticker: Timer?

    var length: Double { player?.duration ?? 0 }

    func toggle(_ r: CallRecording) {
        if id == r.id, let p = player {
            if p.isPlaying { p.pause(); tick(false) } else if begin() { p.play(); tick(true) }
            return
        }
        stop()
        guard begin(), let p = try? AVAudioPlayer(contentsOf: CallRecordings.shared.url(r)) else { return }
        p.delegate = self
        player = p; id = r.id; at = 0
        p.play(); tick(true)
    }

    func seek(_ t: Double) { player?.currentTime = min(max(0, t), length); at = t }

    /// Also when a call comes: the call then has the audio, which is not given back here.
    func stop() {
        guard player != nil else { return }
        player?.stop(); player = nil; id = nil; at = 0
        tick(false)
        release()
    }

    private func begin() -> Bool {
        guard AppModel.shared.callScreen == nil else { AppModel.shared.lastError = String(localized: "Recordings cannot play during a call."); return false }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .spokenAudio)
        try? s.setActive(true)
        return true
    }

    private func release() {
        if AppModel.shared.callScreen == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    private func tick(_ on: Bool) {
        playing = on
        ticker?.invalidate(); ticker = nil
        guard on else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            MainActor.assumeIsolatedCompat {
                let me = RecordingPlayer.shared
                guard let p = me.player else { return }
                me.at = p.currentTime
                if !p.isPlaying { me.tick(false) }   // iOS paused it (another app's sound)
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { MainActor.assumeIsolatedCompat { self.at = 0; self.tick(false); self.release() } }
    }
}

extension AppModel {
    /// The call on the screen can be recorded: it is connected and its audio is on this iPhone.
    var canRecord: Bool { callScreen?.state == "active" }

    func startRecording() {
        guard let c = callScreen, canRecord else { return }
        guard let r = CallRecordings.shared.start(call: c.uuid, number: c.number, name: c.name) else {
            lastError = String(localized: "The recording could not start."); return
        }
        audio.record(r)
        LinkJournal.shared.add("call recording: started")
    }

    func stopRecording() {
        guard CallRecordings.shared.current != nil else { return }
        audio.record(nil)
        CallRecordings.shared.stop { [weak self] saved in
            LinkJournal.shared.add(saved.map { "call recording: saved, \(Int($0.seconds)) s" } ?? "call recording: nothing to save")
            self?.flash(saved == nil ? String(localized: "Nothing was recorded") : String(localized: "Recording saved"))
        }
    }

    /// With every change of the call screen: a recording ends with its call, and never runs into another one.
    func recordingFollowsCall() {
        if callScreen != nil { RecordingPlayer.shared.stop() }
        guard let now = CallRecordings.shared.current else { return }
        if callScreen?.uuid != now.call || callScreen?.state == "ended" { stopRecording() }
    }
}
