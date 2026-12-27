import Perception
import SwiftUI
import TetherCore

/// The pinned conversations on top of Messages: three circles in a row, the first name below, a blue dot and the newest text
/// in a bubble while something is unread (measured on the iPhone's own list: circles of 95 points, 134 from row to row). In
/// Edit Pins each has a minus, and a finger moves it to another place.
struct PinnedGrid<Actions: View>: View {
    @Environment(\.appModel) private var model
    @Environment(\.layoutDirection) private var direction
    let pins: [Conversation]
    let editing: Bool
    let open: (Int64) -> Void
    @ViewBuilder let actions: (Conversation) -> Actions

    /// The one under the finger, and where the finger is.
    @State private var held: Conversation?
    @State private var finger = CGPoint.zero

    private var column: CGFloat { UIScreen.main.bounds.width / 3 }
    private var circle: CGFloat { min(column * 0.648, 112) }
    private var row: CGFloat { circle + 39 }

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let rows = stride(from: 0, to: pins.count, by: 3).map { Array(pins[$0..<min($0 + 3, pins.count)]) }
        VStack(spacing: 0) {
            ForEach(rows, id: \.first?.id) { line in
                HStack(spacing: 0) {
                    ForEach(line) { c in cell(c).opacity(held?.id == c.id ? 0 : 1) }
                    // One or two stand in the middle; below a full row they start at its first place.
                    if rows.count > 1 && line.count < 3 { Spacer(minLength: 0) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .overlay(alignment: .topLeading) {
            if let held {
                cell(held).scaleEffect(1.08).shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                    .position(finger).allowsHitTesting(false).accessibilityHidden(true)
                    .environment(\.layoutDirection, direction)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(DragGesture(minimumDistance: 5).onChanged(move).onEnded { _ in withAnimation(.easeOut(duration: 0.2)) { held = nil } },
                             including: editing ? .all : .subviews)
        .onChangeCompat(of: editing) { _ in held = nil }
    }

    private func cell(_ c: Conversation) -> some View {
        PinnedCell(conversation: c, name: short(c), circle: circle, width: column, height: row, editing: editing, open: { open(c.thread) },
                   unpin: { withAnimation { model.setPinned(c.address, false) } }) { actions(c) }
    }

    /// The first name, as Messages shows it, unless it is a title or two of the pinned share it.
    private func short(_ c: Conversation) -> String { PinName.short(model.displayName(c.address), others: pins.filter { $0.id != c.id }.map { model.displayName($0.address) }, known: model.name(for: c.address) != nil) }

    /// The place under a point of the grid.
    private func place(_ p: CGPoint) -> Int {
        let width = UIScreen.main.bounds.width, x = direction == .rightToLeft ? width - p.x : p.x
        let first = pins.count < 3 ? (width - CGFloat(pins.count) * column) / 2 : 0
        let col = min(max(Int(((x - first) / column).rounded(.down)), 0), min(pins.count, 3) - 1), line = max(Int(p.y / row), 0)
        return min(line * 3 + col, pins.count - 1)
    }

    private func move(_ v: DragGesture.Value) {
        guard editing, !pins.isEmpty else { return }
        if held == nil { held = pins[place(v.startLocation)] }
        finger = v.location
        guard let held, let now = pins.firstIndex(where: { $0.id == held.id }) else { return }
        let to = place(v.location)
        if to != now { withAnimation(.easeInOut(duration: 0.22)) { model.movePin(held.address, to: to, shown: pins) } }
    }
}

private struct PinnedCell<Actions: View>: View {
    @Environment(\.appModel) private var model
    let conversation: Conversation
    /// The short one.
    let name: String
    let circle, width, height: CGFloat
    let editing: Bool
    let open: () -> Void
    let unpin: () -> Void
    @ViewBuilder let actions: () -> Actions

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let full = model.displayName(conversation.address), unread = conversation.unread > 0
        // A tap opens the conversation, holding the circle its menu. Not a context menu: in a list that lifts the whole row.
        Group {
            if editing { circleAndName(full, unread) } else {
                Menu(content: actions, label: { circleAndName(full, unread) }, primaryAction: open).buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(full))
        .accessibilityValue(Text(unread ? MessageText.plain(conversation.last.body) : ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("pin.\(conversation.thread)")
        .overlay(alignment: .top) {
            if editing {
                Button(action: unpin) {
                    Image(systemName: "minus").font(.system(size: 13, weight: .bold)).foregroundStyle(.primary)
                        .frame(width: 26, height: 26).background(Color(.systemGray3), in: Circle()).padding(8).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Unpin \(full)"))
                .accessibilityIdentifier("pin.remove.\(conversation.thread)")
                .offset(x: -circle * 0.37, y: -9)
            }
        }
        .frame(width: width, height: height)
    }

    @ViewBuilder private func circleAndName(_ full: String, _ unread: Bool) -> some View {
        let said = unread && !editing ? PinnedText.shown(MessageText.plain(conversation.last.body)) : nil
        VStack(spacing: 7) {
            Avatar(name: full, photo: model.photo(for: conversation.address), size: circle)
                // A little of its own light below it.
                .background { Avatar(name: "", photo: model.photo(for: conversation.address), size: circle).blur(radius: 9).opacity(0.42).offset(y: 6).accessibilityHidden(true) }
                .overlay(alignment: .top) { if said?.short == true { PinnedText(text: said!.text, short: true, widest: width - 6).offset(x: circle * 0.29, y: -8) } }
                .overlay(alignment: .bottom) { if said?.short == false { PinnedText(text: said!.text, short: false, widest: width - 6).offset(y: -3) } }
            HStack(spacing: 5) {
                if unread { Circle().fill(Color.blue).frame(width: 10.6, height: 10.6).accessibilityHidden(true) }
                Text(name).font(.v(.caption).weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                if model.isMuted(conversation.thread) {
                    Image(systemName: "bell.slash.fill").font(.system(size: 10)).foregroundStyle(.secondary).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: width - 10)
        }
        .frame(width: width, height: height, alignment: .top)
        .contentShape(Rectangle())
    }
}

/// The newest unread text over a pinned picture: a short one large at its upper right, a longer one in smaller letters over
/// its lower part, each with a tail towards the picture.
private struct PinnedText: View {
    let text: String
    let short: Bool
    let widest: CGFloat

    /// Up to seven letters are a short one.
    static func shown(_ text: String) -> (text: String, short: Bool)? { text.isEmpty ? nil : (text, text.count <= 7 && !text.contains("\n")) }

    private static let color = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.215, alpha: 0.97) : UIColor(white: 0.91, alpha: 0.98) })

    var body: some View {
        Text(text).font(.v(short ? .body : .footnote)).foregroundStyle(.primary).lineLimit(short ? 1 : 2).multilineTextAlignment(.leading)
            .environment(\.layoutDirection, TextSide.rightToLeft(text) ? .rightToLeft : .leftToRight)
            .padding(.horizontal, short ? 14 : 10).padding(.vertical, 5)
            .background { RoundedRectangle(cornerRadius: short ? 17 : 13, style: .continuous).fill(Self.color) }
            .background(alignment: short ? .bottom : .topTrailing) {
                PinTail().fill(Self.color).frame(width: 12, height: 9)
                    .scaleEffect(y: short ? 1 : -1).offset(x: short ? -2 : -34, y: short ? 7 : -6)
            }
            .shadow(color: .black.opacity(0.22), radius: 5, y: 2)
            .frame(width: widest)   // wider than the picture it lies on
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The small tail of such a bubble, pointing down.
private struct PinTail: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.midX - 1, y: r.maxY - 1), control: CGPoint(x: r.minX + r.width * 0.34, y: r.minY + 1))
        p.addQuadCurve(to: CGPoint(x: r.midX + 1.5, y: r.maxY - 1), control: CGPoint(x: r.midX, y: r.maxY + 0.6))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - r.width * 0.3, y: r.minY + 1))
        p.closeSubpath()
        return p
    }
}

/// The name below a pinned picture.
enum PinName {
    private static let titles: Set<String> = ["دکتر", "مهندس", "آقای", "آقا", "خانم", "خانوم", "استاد", "حاج", "حاجی", "سید", "dr", "dr.", "mr", "mr.", "mrs", "mrs.", "ms", "ms."]

    /// The first word of a contact's name. All of it when that word is a title, too short to tell, or another one's too.
    static func short(_ name: String, others: [String], known: Bool) -> String {
        func first(_ n: String) -> String { n.split(separator: " ").first.map(String.init) ?? n }
        let f = first(name)
        guard known, f != name, f.count > 2, !titles.contains(f.lowercased()), !others.contains(where: { first($0) == f }) else { return name }
        return f
    }
}

/// Edit Pins: the yellow pin of a row.
struct PinButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "pin.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30).background(Color.yellow, in: Circle()).padding(6).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Pin"))
    }
}
