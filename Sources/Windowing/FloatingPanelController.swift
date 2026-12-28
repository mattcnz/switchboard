import AppKit
import SwiftUI

final class FloatingPanel: NSPanel {
    weak var palette: PaletteViewModel?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let palette, palette.editingTagsFor == nil,
              event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers {
        case "p": if !event.isARepeat { palette.togglePin() }
        case "t": if !event.isARepeat { palette.editTags() }
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, let onCancel {
            onCancel()
        } else {
            super.keyDown(with: event)
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PaletteMetrics: ObservableObject {
    @Published var panelWidth: CGFloat
    init(panelWidth: CGFloat) {
        self.panelWidth = panelWidth
    }
}

// User-resized panel dimensions, so a drag-resize survives close/reopen.
private enum PanelSizeStore {
    private static let widthKey = "panel.width"
    private static let heightKey = "panel.height"

    static func load(defaults: UserDefaults = .standard) -> NSSize? {
        let width = defaults.double(forKey: widthKey)
        let height = defaults.double(forKey: heightKey)
        guard width > 0, height > 0 else { return nil }
        return NSSize(width: width, height: height)
    }

    static func save(_ size: NSSize, defaults: UserDefaults = .standard) {
        defaults.set(size.width, forKey: widthKey)
        defaults.set(size.height, forKey: heightKey)
    }
}

@MainActor
final class FloatingPanelController {
    private var panel: FloatingPanel?
    private var preferredHeight: CGFloat = 0
    private var resizing: Task<Void, Never>?
    private var loading: Task<Void, Never>?
    // Per-panel block observers; removed in hide() so reopening doesn't
    // accumulate one pair per palette open.
    private var panelObservers: [NSObjectProtocol] = []
    private let sourceProvider: () -> [any SwitchItemSource]
    private let activator: WindowActivator
    private let thumbnailProvider: WindowThumbnailProvider
    private let previewsRequested: () -> Bool

    init(
        sourceProvider: @escaping () -> [any SwitchItemSource],
        activator: WindowActivator,
        thumbnailProvider: WindowThumbnailProvider,
        previewsRequested: @escaping () -> Bool
    ) {
        self.sourceProvider = sourceProvider
        self.activator = activator
        self.thumbnailProvider = thumbnailProvider
        self.previewsRequested = previewsRequested
    }

    func toggle() {
        if let p = panel, p.isVisible {
            hide()
        } else {
            show()
        }
    }

    private func show() {
        // Warm the window list before the first cell asks for a thumbnail.
        let provider = thumbnailProvider
        Task { await provider.beginSession() }

        let viewModel = PaletteViewModel(sources: sourceProvider()) { [weak self] item in
            self?.activate(item)
        }

        let screen = targetScreen()
        let visible = screen.visibleFrame
        let defaultSize = NSSize(width: min(900, visible.width - 80), height: min(600, visible.height - 120))
        // Small enough that 4 columns still fit sanely; large enough that the
        // search bar and "no matches" text don't cramp.
        let minSize = NSSize(width: 640, height: 420)
        let maxSize = NSSize(width: visible.width - 40, height: visible.height - 40)

        var size = PanelSizeStore.load() ?? defaultSize
        size.width = min(max(size.width, minSize.width), maxSize.width)
        size.height = min(max(size.height, minSize.height), maxSize.height)

        preferredHeight = size.height
        let metrics = PaletteMetrics(panelWidth: size.width)

        let contentView = CommandPaletteView(
            viewModel: viewModel,
            screenPermission: .shared,
            metrics: metrics,
            previewsRequested: previewsRequested(),
            thumbnailProvider: thumbnailProvider,
            onDismiss: { [weak self] in self?.hide() },
            onLayout: { [weak self] layout in self?.fit(layout) }
        )

        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: size.width, height: size.height),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.palette = viewModel
        panel.minSize = NSSize(width: minSize.width, height: 200)
        panel.maxSize = maxSize
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = true
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false

        let hosting = NSHostingView(rootView: contentView)
        hosting.sizingOptions = []
        hosting.layer?.cornerRadius = PaletteLayout.cornerRadius
        hosting.layer?.masksToBounds = true
        panel.contentView = hosting

        centerPanel(panel)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel

        panelObservers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hide()
            }
        })

        // Only on drag-resize completion, not continuously mid-drag — firing
        // a recapture on every intermediate frame would hammer ScreenCaptureKit.
        panelObservers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didEndLiveResizeNotification,
            object: panel,
            queue: .main
        ) { [weak self, weak panel] _ in
            guard let panel else { return }
            Task { @MainActor [weak self] in
                guard let self, self.panel === panel else { return }
                let size = panel.frame.size
                metrics.panelWidth = size.width
                if panel.palette?.query.isEmpty == true {
                    self.preferredHeight = max(minSize.height, size.height)
                }
                PanelSizeStore.save(NSSize(width: size.width, height: self.preferredHeight))
            }
        })

        loading = Task {
            await viewModel.loadItems()
        }
    }

    private func fit(_ layout: PaletteLayout) {
        // A keystroke can reverse the resize before the preceding frame
        // has changed. Cancel first, even if the new target already fits.
        resizing?.cancel()
        guard let panel, !panel.inLiveResize else { return }
        let start = panel.frame
        var target = layout.frame(from: start, preferredHeight: preferredHeight)
        if let screen = panel.screen {
            target.origin.y = max(target.minY, screen.visibleFrame.minY)
        }
        guard start != target else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrame(target, display: true)
            return
        }
        resizing = Task { @MainActor in
            let began = CACurrentMediaTime()
            while !Task.isCancelled && !panel.inLiveResize {
                let progress = min(1, (CACurrentMediaTime() - began) / 0.14)
                let remaining = pow(1 - progress, 3)
                let height = target.height + ((start.height - target.height) * remaining).rounded()
                let top = target.maxY + ((start.maxY - target.maxY) * remaining).rounded()
                panel.setFrame(NSRect(x: target.minX, y: top - height, width: target.width, height: height),
                               display: true)
                if progress == 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    func hide() {
        guard panel != nil else { return }
        resizing?.cancel()
        resizing = nil
        loading?.cancel()
        loading = nil
        panelObservers.forEach(NotificationCenter.default.removeObserver)
        panelObservers.removeAll()
        panel?.close()
        panel = nil
        let provider = thumbnailProvider
        Task { await provider.endSession() }
    }

    private func activate(_ item: SwitchItem) {
        hide()
        activator.activate(item)
    }

    private func targetScreen() -> NSScreen {
        NSScreen.screens.first(where: {
            $0.frame.contains(NSEvent.mouseLocation)
        }) ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private func centerPanel(_ panel: NSPanel) {
        let sf = targetScreen().visibleFrame
        let pw = panel.frame.width
        let ph = panel.frame.height
        let x = sf.midX - pw / 2
        let y = sf.midY - ph / 2 + sf.height * 0.08
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
