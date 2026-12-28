import AppKit

@MainActor
struct WindowActivator {
    func activate(_ item: SwitchItem) {
        RecentsStore.markActivated(item.recencyKey)

        switch item.kind {
        case .window:
            activateWindow(item)
        case .browserTab:
            activateBrowserTab(item)
        case .context:
            break
        }
    }

    private func activateWindow(_ item: SwitchItem) {
        guard let pid = item.pid else { return }
        if let window = item.axWindow {
            // Restore from the Dock first — raising a minimized window is a no-op.
            var minimizedRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
               (minimizedRef as? Bool) == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        NSRunningApplication(processIdentifier: pid)?.activate(options: [])
    }

    private func activateBrowserTab(_ item: SwitchItem) {
        if let tab = item.axTab {
            activateWindow(item)
            if AXUIElementPerformAction(tab, kAXPressAction as CFString) != .success &&
                AXUIElementSetAttributeValue(tab, kAXSelectedAttribute as CFString, kCFBooleanTrue) != .success {
                NSSound.beep()
            }
            return
        }

        let parts = item.id.split(separator: ":")
        guard parts.count >= 4,
              let windowID = Int(parts[2]),
              let tabIndex = Int(parts[3]) else {
            return
        }

        let activated: Bool
        if let browser = ChromiumBrowser(rawValue: String(parts[1])) {
            let tabID = parts.count >= 5 ? Int(parts[4]) : nil
            activated = ChromeTabSource.activate(
                browser: browser, tabID: tabID, windowID: windowID, tabIndex: tabIndex, tabTitle: item.title
            )
        } else if parts[1] == "safari" {
            activated = SafariTabSource.activate(windowID: windowID, tabIndex: tabIndex)
        } else if parts[1] == "terminal" {
            let tty = parts.count >= 5 ? String(parts[4]) : nil
            activated = TerminalTabSource.activate(tty: tty, windowID: windowID, tabIndex: tabIndex)
        } else {
            return
        }

        if !activated {
            // Palette is already closed; a beep is the honest cheap signal
            // that the tab is gone rather than silently doing nothing.
            NSSound.beep()
        }
    }
}
