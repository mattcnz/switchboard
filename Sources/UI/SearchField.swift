import SwiftUI
import AppKit

struct SearchField: NSViewRepresentable {
    var editingTags = false
    var placeholder = "Search windows, tabs or #tags…"
    @Binding var text: String
    var onUpArrow: () -> Void
    var onDownArrow: () -> Void
    var onLeftArrow: () -> Void
    var onRightArrow: () -> Void
    var onReturn: () -> Void
    var onEscape: () -> Void

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.isBezeled = false
        field.backgroundColor = .clear
        field.focusRingType = .none
        let font = NSFont.systemFont(ofSize: 19)
        field.font = font
        field.textColor = .labelColor
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: NSColor.secondaryLabelColor,
                .font: font
            ]
        )
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        // Keep closures fresh so the coordinator always calls current captures.
        context.coordinator.onUpArrow = onUpArrow
        context.coordinator.onDownArrow = onDownArrow
        context.coordinator.onLeftArrow = onLeftArrow
        context.coordinator.onRightArrow = onRightArrow
        context.coordinator.onReturn = onReturn
        context.coordinator.onEscape = onEscape
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(editingTags: editingTags, text: $text, onUpArrow: onUpArrow, onDownArrow: onDownArrow,
                    onLeftArrow: onLeftArrow, onRightArrow: onRightArrow,
                    onReturn: onReturn, onEscape: onEscape)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        @Binding var text: String
        var onUpArrow: () -> Void
        var onDownArrow: () -> Void
        var onLeftArrow: () -> Void
        var onRightArrow: () -> Void
        var onReturn: () -> Void
        var onEscape: () -> Void

        let editingTags: Bool

        init(editingTags: Bool, text: Binding<String>, onUpArrow: @escaping () -> Void,
             onDownArrow: @escaping () -> Void, onLeftArrow: @escaping () -> Void,
             onRightArrow: @escaping () -> Void, onReturn: @escaping () -> Void,
             onEscape: @escaping () -> Void) {
            self.editingTags = editingTags
            _text = text
            self.onUpArrow = onUpArrow
            self.onDownArrow = onDownArrow
            self.onLeftArrow = onLeftArrow
            self.onRightArrow = onRightArrow
            self.onReturn = onReturn
            self.onEscape = onEscape
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            text = field.stringValue
        }

        // Called by the field editor for command selectors — this is the correct
        // intercept point because the field editor (NSTextView) is the actual
        // first responder while the text field is being edited, so keyDown on
        // the NSTextField subclass never fires.
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if editingTags &&
                commandSelector != #selector(NSResponder.insertNewline(_:)) &&
                commandSelector != #selector(NSResponder.cancelOperation(_:)) { return false }
            switch commandSelector {
            case #selector(NSResponder.moveUp(_:)):      onUpArrow();   return true
            case #selector(NSResponder.moveDown(_:)):    onDownArrow(); return true
            // Grid navigation takes ←/→; ⌥← and ⌘← still edit the query since
            // those arrive as different selectors.
            case #selector(NSResponder.moveLeft(_:)):    onLeftArrow();  return true
            case #selector(NSResponder.moveRight(_:)):   onRightArrow(); return true
            case #selector(NSResponder.insertTab(_:)):   onRightArrow(); return true
            case #selector(NSResponder.insertBacktab(_:)): onLeftArrow(); return true
            case #selector(NSResponder.insertNewline(_:)): onReturn();  return true
            case #selector(NSResponder.cancelOperation(_:)): onEscape(); return true
            default: return false
            }
        }
    }
}
