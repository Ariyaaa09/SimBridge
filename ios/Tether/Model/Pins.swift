import Foundation
import TetherCore

// SimBridge: pinned conversations, as Messages has them: up to nine circles on top of the list. This iPhone's own; kept by
// the person (SpamChoices.key), so a conversation that Android files anew stays pinned.

extension AppModel {
    static let mostPins = 9
    static let pinsKey = "register.pins"

    func isPinned(_ address: String) -> Bool { pins.contains(SpamChoices.key(address)) }

    func setPinned(_ address: String, _ on: Bool) {
        let k = SpamChoices.key(address)
        guard on != pins.contains(k) else { return }
        if !on { pins.removeAll { $0 == k }; return }
        // One that is hidden for now (its texts are not here) does not take a place away.
        let there = pins.filter { p in data.sms.contains { SpamChoices.key($0.addr) == p } }
        guard there.count < Self.mostPins else { flash(String(localized: "You can pin up to 9 conversations.")); return }
        pins.append(k)
    }

    /// The pinned ones out of these, in their order. Somebody's own conversation comes before their part of a bulk text.
    func pinned(_ all: [Conversation]) -> [Conversation] {
        guard !pins.isEmpty else { return [] }
        let byKey = Dictionary(grouping: all) { SpamChoices.key($0.address) }
        return Array(pins.compactMap { k in
            guard let own = byKey[k] else { return nil }
            return own.first { !SharedThreads.isVirtual($0.thread) } ?? own.first
        }.prefix(Self.mostPins))
    }

    /// Edit Pins: this one to that place among those that are shown.
    func movePin(_ address: String, to place: Int, shown: [Conversation]) {
        let k = SpamChoices.key(address)
        var keys = shown.map { SpamChoices.key($0.address) }
        guard let from = keys.firstIndex(of: k), keys.indices.contains(place), from != place else { return }
        keys.remove(at: from); keys.insert(k, at: place)
        pins = keys + pins.filter { !keys.contains($0) }
    }

    /// A conversation deleted here loses its pin, unless something of it is left.
    func dropPinIfGone(_ key: String) {
        guard pins.contains(key), !data.sms.contains(where: { SpamChoices.key($0.addr) == key }) else { return }
        pins.removeAll { $0 == key }
    }
}
