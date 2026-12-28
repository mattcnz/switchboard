import AppKit
import SwiftUI

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private static let shared = SettingsWindow()
    private let window: NSPanel

    private override init() {
        let view = AppSettingsView(
            settings: .shared,
            permissionManager: .shared,
            launchAtLoginManager: .shared,
            screenPermission: .shared
        )
        let controller = NSHostingController(rootView: view)
        window = NSPanel(
            contentRect: NSRect(origin: .zero, size: controller.view.fittingSize),
            styleMask: [.titled, .closable, .miniaturizable, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        window.contentViewController = controller
        super.init()
        window.title = "Switchboard Settings"
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
    }

    static func show() {
        if shared.window.isMiniaturized {
            shared.window.deminiaturize(nil)
        } else {
            shared.bringToFront()
        }
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        bringToFront()
    }

    func windowDidResignKey(_ notification: Notification) {
        window.level = .normal
    }

    private func bringToFront() {
        // Like the search panel, take keyboard focus without requiring the
        // current app to yield activation. Float only while Settings has focus.
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}
