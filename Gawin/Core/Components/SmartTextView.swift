import SwiftUI
import UIKit

final class KeyAwareTextView: UITextView {
    var autocompleteActive: Bool = false
    var onArrowUp: (() -> Void)?
    var onArrowDown: (() -> Void)?
    var onAutocompleteConfirm: (() -> Void)?

    override var keyCommands: [UIKeyCommand]? {
        guard autocompleteActive else { return super.keyCommands }
        return [
            UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(handleArrowUp)),
            UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(handleArrowDown)),
            UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(handleReturn)),
        ]
    }

    @objc private func handleArrowUp() { onArrowUp?() }
    @objc private func handleArrowDown() { onArrowDown?() }
    @objc private func handleReturn() { onAutocompleteConfirm?() }
}

struct SmartTextView: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String = ""
    var font: UIFont = .preferredFont(forTextStyle: .title3)
    var tokens: [TextToken]
    var shouldFocus: Bool = false
    var onReturn: (() -> Void)?
    var onTokenDeleted: ((TextToken) -> Void)?
    var onTokenTapped: ((TextToken) -> Void)?
    var autocompleteActive: Bool = false
    var onArrowUp: (() -> Void)?
    var onArrowDown: (() -> Void)?
    var onAutocompleteConfirm: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = KeyAwareTextView()
        tv.delegate = context.coordinator
        tv.font = font
        tv.backgroundColor = .clear
        tv.textColor = .label
        tv.isScrollEnabled = false
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.autocapitalizationType = .sentences
        tv.returnKeyType = .done

        let lbl = UILabel()
        lbl.text = placeholder
        lbl.font = font
        lbl.textColor = .placeholderText
        lbl.tag = 999
        lbl.translatesAutoresizingMaskIntoConstraints = false
        tv.addSubview(lbl)
        NSLayoutConstraint.activate([
            lbl.leadingAnchor.constraint(equalTo: tv.leadingAnchor),
            lbl.topAnchor.constraint(equalTo: tv.topAnchor),
        ])

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = context.coordinator
        tv.addGestureRecognizer(tap)

        return tv
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? UIScreen.main.bounds.width
        let fittingSize = uiView.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        return CGSize(width: width, height: min(fittingSize.height, 80))
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self

        if let keyAware = tv as? KeyAwareTextView {
            keyAware.autocompleteActive = autocompleteActive
            keyAware.onArrowUp = onArrowUp
            keyAware.onArrowDown = onArrowDown
            keyAware.onAutocompleteConfirm = onAutocompleteConfirm
        }

        if tv.text != text {
            let oldLen = (tv.text ?? "").utf16.count
            tv.text = text
            let newLen = (tv.text ?? "").utf16.count
            // If text grew (autocomplete), move cursor to end; otherwise keep position
            if newLen > oldLen {
                tv.selectedRange = NSRange(location: newLen, length: 0)
            } else {
                tv.selectedRange = NSRange(location: min(newLen, newLen), length: 0)
            }
        }

        context.coordinator.applyHighlights(tv)
        tv.viewWithTag(999)?.isHidden = !(tv.text ?? "").isEmpty

        if shouldFocus && !tv.isFirstResponder && !context.coordinator.hasFocused {
            context.coordinator.hasFocused = true
            DispatchQueue.main.async { tv.becomeFirstResponder() }
        } else if !shouldFocus {
            context.coordinator.hasFocused = false
        }
    }

    class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: SmartTextView
        var hasFocused = false
        private var isUpdating = false

        init(_ parent: SmartTextView) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            guard !isUpdating else { return }
            parent.text = textView.text ?? ""
            textView.viewWithTag(999)?.isHidden = !(textView.text ?? "").isEmpty
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText: String) -> Bool {
            if replacementText == "\n" {
                parent.onReturn?()
                return false
            }

            // Atomic deletion: backspace into a token deletes the whole token
            guard replacementText.isEmpty, range.length > 0 else { return true }

            for token in parent.tokens {
                let overlap = NSIntersectionRange(range, token.range).length > 0
                let atEnd = range.location + range.length == token.range.location + token.range.length
                    && range.location >= token.range.location
                guard overlap || atEnd else { continue }

                isUpdating = true
                let ns = (textView.text ?? "") as NSString
                var newText = ns.replacingCharacters(in: token.range, with: "")
                while newText.contains("  ") { newText = newText.replacingOccurrences(of: "  ", with: " ") }
                newText = newText.trimmingCharacters(in: .whitespaces)

                textView.text = newText
                parent.text = newText
                textView.selectedRange = NSRange(location: min(token.range.location, newText.utf16.count), length: 0)
                textView.viewWithTag(999)?.isHidden = !newText.isEmpty
                isUpdating = false
                parent.onTokenDeleted?(token)
                return false
            }

            return true
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let tv = gesture.view as? UITextView,
                  let pos = tv.closestPosition(to: gesture.location(in: tv)) else { return }
            let offset = tv.offset(from: tv.beginningOfDocument, to: pos)

            for token in parent.tokens where offset >= token.range.location
                && offset < token.range.location + token.range.length {
                parent.onTokenTapped?(token)
                return
            }
        }

        func gestureRecognizer(
            _ gr: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }

        func applyHighlights(_ tv: UITextView) {
            guard let text = tv.text, !text.isEmpty else { return }
            let full = NSRange(location: 0, length: (text as NSString).length)
            let storage = tv.textStorage

            isUpdating = true
            storage.beginEditing()
            storage.removeAttribute(.backgroundColor, range: full)
            storage.addAttribute(.foregroundColor, value: UIColor.label, range: full)
            storage.addAttribute(.font, value: parent.font, range: full)

            for token in parent.tokens {
                guard token.range.location + token.range.length <= full.length else { continue }
                let c = UIColor(token.color)
                storage.addAttribute(.backgroundColor, value: c.withAlphaComponent(0.15), range: token.range)
                storage.addAttribute(.foregroundColor, value: c, range: token.range)
            }
            storage.endEditing()
            isUpdating = false
        }
    }
}
