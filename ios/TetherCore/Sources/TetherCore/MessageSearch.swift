import Foundation

/// The search of Messages. It works beside the screen: every text is folded (SearchText.fold) once and kept as bytes, so
/// that a letter more in the field costs a look through memory and nothing else.
public actor MessageSearch {
    public struct Found: Sendable, Equatable {
        /// What was looked for.
        public var query: String
        /// Conversations whose person, number or sender matches, the newest first.
        public var people: [Int64]
        /// Texts with the words in them, the newest first.
        public var texts: [Sms]

        public init(query: String, people: [Int64], texts: [Sms]) { self.query = query; self.people = people; self.texts = texts }
        public var isEmpty: Bool { people.isEmpty && texts.isEmpty }
    }

    private struct Entry { let body: String; let bytes: ContiguousArray<UInt8> }
    private var entries: [Int64: Entry] = [:]

    public init() {}

    /// Folds what is new since the last time; what is gone is forgotten.
    public func prepare(_ all: [Sms]) {
        for (i, m) in all.enumerated() {
            if let e = entries[m.id], e.body == m.body { continue }
            entries[m.id] = Entry(body: m.body, bytes: ContiguousArray(SearchText.fold(m.body).utf8))
            if i % 512 == 0 && Task.isCancelled { return }
        }
        if entries.count > all.count + 500 {
            let there = Set(all.map(\.id))
            entries = entries.filter { there.contains($0.key) }
        }
    }

    /// `names`: the contacts' names by the number's key (PhoneNumber.matchKey). Nil when it was cancelled meanwhile.
    public func find(_ typed: String, in all: [Sms], names: [String: String], most: Int = 200) -> Found? {
        let q = SearchText.Query(typed)
        guard !q.text.isEmpty else { return Found(query: typed, people: [], texts: []) }
        prepare(all)
        if Task.isCancelled { return nil }
        let needle = ContiguousArray(q.text.utf8)
        var hits: [Sms] = []
        var newest: [Int64: (date: Int64, address: String)] = [:]
        for m in all {
            if m.date >= newest[m.thread]?.date ?? .min { newest[m.thread] = (m.date, m.addr) }
            if let e = entries[m.id], Self.holds(e.bytes, needle) { hits.append(m) }
        }
        if Task.isCancelled { return nil }
        let people = newest.filter { _, last in
            let name = names[PhoneNumber.matchKey(last.address)]
            return q.matches(names: [name ?? "", last.address], numbers: [last.address])
        }.sorted { ($0.value.date, $0.key) > ($1.value.date, $1.key) }.map(\.key)
        hits.sort { ($0.date, $0.id) > ($1.date, $1.id) }
        return Found(query: typed, people: people, texts: Array(hits.prefix(most)))
    }

    private static func holds(_ text: ContiguousArray<UInt8>, _ needle: ContiguousArray<UInt8>) -> Bool {
        guard !needle.isEmpty, text.count >= needle.count else { return false }
        return text.withUnsafeBytes { t in needle.withUnsafeBytes { n in memmem(t.baseAddress!, t.count, n.baseAddress!, n.count) != nil } }
    }

    /// The part of a text to show for a hit: from a little before the words.
    public static func excerpt(_ body: String, for typed: String, before: Int = 24) -> String {
        let flat = body.replacingOccurrences(of: "\n", with: " ")
        let word = typed.trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty, let r = flat.range(of: word, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]),
              flat.distance(from: flat.startIndex, to: r.lowerBound) > before + 12 else { return flat }
        let start = flat.index(r.lowerBound, offsetBy: -before)
        // From the beginning of a word.
        let from = flat[start..<r.lowerBound].firstIndex(of: " ").map { flat.index(after: $0) } ?? start
        return "…" + flat[from...]
    }
}
