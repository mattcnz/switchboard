import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let cycleWindows = Self("cycleWindows", default: .init(.tab, modifiers: .option))
    static let toggleSwitchboard = Self("toggleSwitchboard", default: .init(.space, modifiers: .option))
}

@MainActor
final class HotkeyManager {
    private let switcher = QuickSwitcher()

    init(panel: FloatingPanelController) {
        KeyboardShortcuts.onKeyUp(for: .toggleSwitchboard) { [weak switcher] in
            switcher?.cancel()
            panel.toggle()
        }
        KeyboardShortcuts.onKeyDown(for: .cycleWindows) { [weak switcher] in
            guard let shortcut = KeyboardShortcuts.getShortcut(for: .cycleWindows),
                  shortcut != KeyboardShortcuts.getShortcut(for: .toggleSwitchboard) else { return }
            panel.hide()
            switcher?.advance(modifiers: shortcut.modifiers)
        }
    }
}
