import Foundation

/// SimBridge: both sides of a call on one track. They arrive on their own, a little apart; what both have is mixed at
/// once, and when one of them is far ahead (the other stopped for a while) it goes on alone.
public struct RecordingMix: Sendable {
    public let rate: Int
    private var near: [Int16] = []
    private var far: [Int16] = []
    private let lead: Int

    public init(rate: Int) { self.rate = rate; lead = rate * 2 / 5 }

    /// This iPhone's microphone; returns what can be written now.
    public mutating func add(near pcm: [Int16], rate r: Int) -> [Int16] { near += Self.resample(pcm, from: r, to: rate); return take() }
    /// The other side.
    public mutating func add(far pcm: [Int16], rate r: Int) -> [Int16] { far += Self.resample(pcm, from: r, to: rate); return take() }

    /// The rest, at the end.
    public mutating func finish() -> [Int16] { take(all: true) }

    private mutating func take(all: Bool = false) -> [Int16] {
        let longest = max(near.count, far.count), both = min(near.count, far.count)
        let n = all ? longest : max(both, longest - lead)
        guard n > 0 else { return [] }
        var out = [Int16](repeating: 0, count: n)
        for i in 0..<n {
            let a = i < near.count ? Int(near[i]) : 0, b = i < far.count ? Int(far[i]) : 0
            out[i] = Int16(clamping: a + b)
        }
        near.removeFirst(min(n, near.count)); far.removeFirst(min(n, far.count))
        return out
    }

    /// The codec can change its rate within a call (8 or 16 kHz); the file keeps one.
    static func resample(_ pcm: [Int16], from: Int, to: Int) -> [Int16] {
        guard from != to, from > 0, to > 0, !pcm.isEmpty else { return pcm }
        let n = pcm.count * to / from
        return (0..<n).map { i in
            let at = Double(i) * Double(from) / Double(to), k = Int(at), f = at - Double(k)
            let a = Double(pcm[min(k, pcm.count - 1)]), b = Double(pcm[min(k + 1, pcm.count - 1)])
            return Int16(clamping: Int((a + (b - a) * f).rounded()))
        }
    }
}
