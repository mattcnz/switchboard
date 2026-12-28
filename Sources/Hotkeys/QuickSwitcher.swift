import AppKit
import SwiftUI

@MainActor
final class QuickSwitcher {
    private var cycle: RecentWindowCycle?
    private var selection: SwitchItem?
    private var panel: FloatingPanel?
    private var monitor: Task<Void, Never>?
    private var began = ContinuousClock.now

    func advance(modifiers: NSEvent.ModifierFlags) {
        let tracker = FocusTracker.shared
        if cycle == nil {
            cycle = RecentWindowCycle(history: tracker.mruWindowIDs)
            began = .now
        }
        guard let item = cycle?.next(resolve: tracker.resolve) else {
            cancel()
            return
        }
        selection = item
        if panel != nil { show(item) }
        guard monitor == nil else { return }

        // The shortcut key can go up while Option is still held. Sample the
        // modifier only during a cycle, without installing a global event tap.
        let held = modifiers.intersection([.option, .control, .command, .shift])
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let selection = self.selection else { return }
                if held.isEmpty || !NSEvent.modifierFlags.isSuperset(of: held) {
                    self.cancel()
                    WindowActivator().activate(selection)
                    return
                }
                if self.panel == nil && self.began.duration(to: .now) >= .milliseconds(160) {
                    self.show(selection)
                }
                try? await Task.sleep(for: .milliseconds(12))
            }
        }
    }

    func cancel() {
        monitor?.cancel()
        monitor = nil
        cycle = nil
        selection = nil
        panel?.close()
        panel = nil
    }

    private func show(_ item: SwitchItem) {
        let hud = panel ?? FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 410, height: 92),
            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false
        )
        hud.contentView = NSHostingView(rootView: QuickSelection(item: item))
        guard panel == nil else { return }
        hud.isReleasedWhenClosed = false
        hud.level = .floating
        hud.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hud.isOpaque = false
        hud.backgroundColor = .clear
        hud.onCancel = { [weak self] in self?.cancel() }
        hud.center()
        hud.makeKeyAndOrderFront(nil)
        panel = hud
    }
}

private struct QuickSelection: View {
    let item: SwitchItem

    var body: some View {
        HStack(spacing: 14) {
            if let icon = item.icon {
                Image(nsImage: icon).resizable().frame(width: 48, height: 48)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayTitle).font(.headline).lineLimit(1).truncationMode(.middle)
                Text(item.appName).foregroundStyle(.secondary)
            }
            Spacer()
            Text("Esc").font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
