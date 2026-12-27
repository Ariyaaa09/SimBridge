import Perception
import SwiftUI
import TetherCore

/// The pinned conversations on top of Messages: three circles in a row, the name below, a blue dot and the newest text in a
/// bubble while something is unread. In Edit Pins each has a minus, and a finger moves it to another place.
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

    private static var side: CGFloat { 12 }
    private var column: CGFloat { (UIScreen.main.bounds.width - 2 * Self.side) / 3 }
    private var circle: CGFloat { min(column * 0.7, 108) }
    private var row: CGFloat { circle + 52 }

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
        .padding(.horizontal, Self.side)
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
        PinnedCell(conversation: c, circle: circle, width: column, height: row, editing: editing, open: { open(c.thread) },
                   unpin: { withAnimation { model.setPinned(c.address, false) } }) { actions(c) }
    }

    /// The place under a point of the grid.
    private func place(_ p: CGPoint) -> Int {
        let width = UIScreen.main.bounds.width, x = direction == .rightToLeft ? width - p.x : p.x
        let first = pins.count < 3 ? (width - CGFloat(pins.count) * column) / 2 : Self.side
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
    let circle, width, height: CGFloat
    let editing: Bool
    let open: () -> Void
    let unpin: () -> Void
    @ViewBuilder let actions: () -> Actions

    var body: some View { WithPerceptionTracking { bodyContent } }

    @ViewBuilder private var bodyContent: some View {
        let name = model.displayName(conversation.address), unread = conversation.unread > 0
        Button { if !editing { open() } } label: {
            VStack(spacing: 7) {
                Avatar(name: name, photo: model.photo(for: conversation.address), size: circle)
                    .overlay(alignment: .top) { if unread && !editing { said } }
                HStack(spacing: 5) {
                    if unread { Circle().fill(Color.blue).frame(width: 9, height: 9).accessibilityHidden(true) }
                    Text(name).font(.v(.footnote)).foregroundStyle(.secondary).lineLimit(1)
                    if model.isMuted(conversation.thread) {
                        Image(systemName: "bell.slash.fill").font(.system(size: 10)).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: width - 10)
            }
            .frame(width: width, height: height - 8)
            .contentShape(Rectangle())
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu { if !editing { actions() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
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
                .accessibilityLabel(Text("Unpin \(name)"))
                .accessibilityIdentifier("pin.remove.\(conversation.thread)")
                .offset(x: -circle * 0.37, y: (height - circle - 52) / 2)
            }
        }
        .frame(width: width, height: height)
    }

    /// The newest text over the picture's upper edge, with the two dots of a thought.
    private var said: some View {
        let text = MessageText.plain(conversation.last.body), color = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.23, alpha: 1) : UIColor(white: 0.9, alpha: 1) })
        return Text(text).font(.v(.caption)).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
            .environment(\.layoutDirection, TextSide.rightToLeft(text) ? .rightToLeft : .leftToRight)
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(color, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(alignment: .bottom) {
                Circle().fill(color).frame(width: 10, height: 10).offset(x: -8, y: 5)
            }
            .overlay(alignment: .bottom) {
                Circle().fill(color).frame(width: 5, height: 5).offset(x: -2, y: 13)
            }
            .shadow(color: .black.opacity(0.16), radius: 4, y: 1)
            .frame(width: width - 8)
            .fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(.top) { $0.height * 0.42 }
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
