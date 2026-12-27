import SwiftUI
import UIKit

/// SimBridge: Copy and Paste for the number on the Keypad, as in Phone: held, the whole place above the keys opens the
/// system's own edit menu, also while nothing is typed. Its Paste counts as the owner's wish, so iOS does not ask
/// whether the app may read what was copied in another one.
struct NumberEditMenu: UIViewRepresentable {
    let number: String
    let paste: (String) -> Void

    func makeUIView(context: Context) -> NumberEditView { NumberEditView() }
    func updateUIView(_ v: NumberEditView, context: Context) { v.number = number; v.pasted = paste }
}

final class NumberEditView: UIView, UIEditMenuInteractionDelegate {
    var number = ""
    var pasted: (String) -> Void = { _ in }
    private lazy var menu = UIEditMenuInteraction(delegate: self)

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isAccessibilityElement = false
        addInteraction(menu)
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held)))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not from a nib") }

    /// The menu asks the first responder what it can do. No keyboard comes with it: this is no text field.
    override var canBecomeFirstResponder: Bool { true }

    @objc private func held(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, !number.isEmpty || UIPasteboard.general.hasStrings else { return }
        becomeFirstResponder()
        let c = UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: bounds.midX, y: bounds.maxY))
        c.preferredArrowDirection = .up   // below the number, where it hides nothing
        menu.presentEditMenu(with: c)
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        switch action {
        case #selector(copy(_:)): return !number.isEmpty
        case #selector(paste(_:)): return UIPasteboard.general.hasStrings
        default: return false
        }
    }

    override func copy(_ sender: Any?) { UIPasteboard.general.string = number }
    override func paste(_ sender: Any?) { if let s = UIPasteboard.general.string { pasted(s) } }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect { bounds }
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, willDismissMenuFor configuration: UIEditMenuConfiguration, animator: any UIEditMenuInteractionAnimating) {
        animator.addCompletion { [weak self] in _ = self?.resignFirstResponder() }
    }
}
