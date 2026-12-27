import AppIntents
import TetherCore

/// "Call with <app>" for Shortcuts and Siri (App Intents need no entitlement). The number may be any text: a
/// Shortcut that receives text or a contact from the Share Sheet passes it here and the first phone number is used.
struct CallNumberIntent: AppIntent {
    static let title: LocalizedStringResource = "Call a Number"
    static let description = IntentDescription("Calls a number through the Android phone.")
    static let openAppWhenRun = true

    @Parameter(title: "Number", requestValueDialog: "Which number?")
    var number: String

    static var parameterSummary: some ParameterSummary { Summary("Call \(\.$number)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let n = DialLink.number(fromLink: number) ?? DialLink.findNumber(in: number) ?? DialLink.dialable(number) else {
            throw $number.needsValueError("That is not a phone number. Which number?")
        }
        // Run by the owner from Shortcuts or Siri: dial at once when linked, otherwise the app asks.
        Router.shared.callNow(n)
        return .result()
    }
}

/// SimBridge: somebody Siri can call by name.
struct CallPerson: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Person"
    static let defaultQuery = CallPersonQuery()

    /// The contact's id on the Android phone.
    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    /// Siri knows this many people by the phrases below: with four phrases for each it stays under iOS's 1000.
    static let most = 200

    /// The people for Siri, those called most likely first: favourites, then by how often they are in Recents.
    static func order(_ contacts: [Contact], favourites: [Int64], recents: [CallEntry]) -> [Contact] {
        var calls: [String: Int] = [:]
        for r in recents { calls[PhoneNumber.matchKey(r.num), default: 0] += 1 }
        let place = Dictionary(favourites.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let ranked = contacts.filter { !$0.phones.isEmpty && !spoken($0.name).isEmpty }.map { c in
            (c, place[c.id] ?? Int.max, c.phones.reduce(0) { $0 + (calls[PhoneNumber.matchKey($1.n)] ?? 0) })
        }
        return ranked.sorted { ($0.1, -$0.2, $0.0.name) < ($1.1, -$1.2, $1.0.name) }.prefix(most).map(\.0)
    }

    /// The name as it is said: without the emoji people put in it.
    static func spoken(_ name: String) -> String {
        let kept = name.unicodeScalars.filter { s in
            !(s.properties.isEmojiPresentation || s.properties.generalCategory == .otherSymbol || s.properties.generalCategory == .modifierSymbol
              || s.value == 0xFE0F || s.value == 0x200D)
        }
        return String(String.UnicodeScalarView(kept)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    init(_ c: Contact) { id = String(c.id); name = Self.spoken(c.name) }
}

struct CallPersonQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [CallPerson] {
        let ids = Set(identifiers)
        return AppModel.shared.data.contacts.filter { ids.contains(String($0.id)) && !$0.phones.isEmpty }.map { CallPerson($0) }
    }

    @MainActor func entities(matching string: String) async throws -> [CallPerson] {
        AppModel.shared.data.contacts.filter { !$0.phones.isEmpty && SearchText.matches(string, names: [$0.name], numbers: []) }.prefix(20).map { CallPerson($0) }
    }

    @MainActor func suggestedEntities() async throws -> [CallPerson] { AppModel.shared.siriPeople.map { CallPerson($0) } }
}

/// "Hey Siri, Bridge Ali."
struct CallPersonIntent: AppIntent {
    static let title: LocalizedStringResource = "Call a Person"
    static let description = IntentDescription("Calls one of your contacts through the Android phone.")
    static let openAppWhenRun = true

    @Parameter(title: "Person", requestValueDialog: "Who?")
    var person: CallPerson

    static var parameterSummary: some ParameterSummary { Summary("Call \(\.$person)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let n = AppModel.shared.numberToCall(person.id) else { throw $person.needsValueError("Who?") }
        Router.shared.callNow(n)
        return .result()
    }
}

/// SimBridge: the photo behind calls, for a shortcut that knows the wallpaper (iOS gives it to no app by itself).
struct SetCallBackgroundIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Call Background"
    static let description = IntentDescription("Puts a photo, blurred, behind the calls of people without a poster.")

    @Parameter(title: "Photo", supportedTypeIdentifiers: ["public.image"])
    var photo: IntentFile

    static var parameterSummary: some ParameterSummary { Summary("Set the call background to \(\.$photo)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard await CallBackground.shared.choose(photo.data) else { throw $photo.needsValueError("That is not a photo.") }
        return .result()
    }
}

extension AppModel {
    var siriPeople: [Contact] { CallPerson.order(data.contacts, favourites: favourites.map(\.id), recents: data.recents) }

    /// Somebody's number: the one they were last on the phone with, else their first.
    func numberToCall(_ contact: String) -> String? {
        guard let id = Int64(contact), let c = data.contacts.first(where: { $0.id == id }) else { return nil }
        let keys = Set(c.phones.map { PhoneNumber.matchKey($0.n) }).subtracting([""])
        if let last = data.recents.first(where: { keys.contains(PhoneNumber.matchKey($0.num)) }),
           let p = c.phones.first(where: { PhoneNumber.matchKey($0.n) == PhoneNumber.matchKey(last.num) }) { return p.n }
        return c.phones.first?.n
    }

    /// Tells Siri the names again when they changed.
    func tellSiri() {
        guard !AppModel.demoMode && !AppModel.runningTests else { return }
        let names = siriPeople.map { "\($0.id) \($0.name)" }.hashValue
        guard names != siriNames else { return }
        siriNames = names
        TetherShortcuts.updateAppShortcutParameters()
    }
}

/// The app is "Phone" on the Home Screen, as Apple's own: for Siri it is Bridge (INAlternativeAppNames). Every phrase
/// is also in en.lproj/AppShortcuts.strings: the app's first language is Persian, which Siri does not speak.
struct TetherShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CallPersonIntent(),
                    phrases: ["\(.applicationName) \(\.$person)", "\(.applicationName) call \(\.$person)",
                              "Call \(\.$person) with \(.applicationName)", "Call \(\.$person) on \(.applicationName)"],
                    shortTitle: "Call a Person", systemImageName: "phone.fill")
        AppShortcut(intent: CallNumberIntent(),
                    phrases: ["Call with \(.applicationName)", "Call a number with \(.applicationName)"],
                    shortTitle: "Call a Number", systemImageName: "phone")
    }
}
