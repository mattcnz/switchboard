import AppKit

actor AccessibilityTabSource: SwitchItemSource {
    let target: TabApplication

    private var initial: [SwitchItem]?

    init(target: TabApplication) {
        self.target = target
    }

    // One source per palette open. Retry an empty result once while an
    // Electron process is enabling its accessibility tree.
    func snapshot() async -> [SwitchItem] {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: target.rawValue)
        let items = apps.flatMap { scan($0) }
        if !items.isEmpty || apps.isEmpty || !target.usesElectron { initial = items }
        return items
    }

    func freshSnapshot() async -> [SwitchItem] {
        if let initial { return initial }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return [] }
        return await snapshot()
    }

    private func scan(_ app: NSRunningApplication) -> [SwitchItem] {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        if target.usesElectron && root.read("AXManualAccessibility") != true {
            AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        if target == .firefox && root.read("AXEnhancedUserInterface") != true {
            AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        }
        let windows: [AXUIElement] = root.read(kAXWindowsAttribute) ?? []
        let icon = app.icon
        return windows.flatMap { window -> [SwitchItem] in
            let title: String = window.read(kAXTitleAttribute) ?? ""
            let project = target.projectName(windowTitle: title)
            return tabs(in: window).compactMap { tab in
                guard let label = tab.tabLabel else { return nil }
                let id = "ax:\(app.processIdentifier):\(CFHash(window)):\(CFHash(tab))"
                return SwitchItem(
                    id: id, kind: .browserTab, appName: target.name, appBundleID: target.rawValue,
                    title: label, icon: icon, pid: app.processIdentifier, axWindow: window,
                    axTab: tab, recencyKey: "tab:\(target.rawValue):\(project ?? ""):\(label)",
                    subtitle: project, isActiveTab: tab.isActive(in: target)
                )
            }
        }
    }

    // Breadth first so long sidebars can't crowd out the window's tab strip.
    // Never descend into browser documents, editor text, trees or tables.
    private func tabs(in window: AXUIElement) -> [AXUIElement] {
        var queue = [(window, false)]
        var visited = Set<CFHashCode>()
        var tabs: [AXUIElement] = []
        var index = 0
        let deadline = ContinuousClock.now + .milliseconds(350)
        while index < queue.count && index < 600 && !Task.isCancelled && .now < deadline {
            let (element, insideWebArea) = queue[index]
            index += 1
            guard visited.insert(CFHash(element)).inserted,
                  let role: String = element.read(kAXRoleAttribute),
                  target.shouldDescend(role: role, insideWebArea: insideWebArea) else { continue }

            if target.isEditor && role == "AXWebArea" {
                // Chromium exposes a flat tab list here. Skip the activity
                // bar, inspector panels and other non-file tabs.
                let all: [AXUIElement] = element.read(kAXTabsAttribute) ?? []
                let files = all.filter { tab in
                    let classes: [String] = tab.read("AXDOMClassList") ?? []
                    return classes.contains("tab")
                }
                if !files.isEmpty {
                    tabs.append(contentsOf: files)
                    continue
                }
            }
            if role == kAXTabGroupRole || role == "AXTabBar" {
                guard target.acceptsGroup(classes: element.read("AXDOMClassList") ?? []) else { continue }
                let strip: [AXUIElement] = element.read(kAXTabsAttribute) ?? []
                if !strip.isEmpty {
                    tabs.append(contentsOf: strip)
                } else {
                    let children: [AXUIElement] = element.read(kAXChildrenAttribute) ?? []
                    tabs.append(contentsOf: children.filter { $0.isTabControl })
                }
                continue
            }
            let children: [AXUIElement] = element.read(kAXChildrenAttribute) ?? []
            let isWeb = insideWebArea || role == "AXWebArea"
            queue.append(contentsOf: children.prefix(600 - queue.count).map { ($0, isWeb) })
        }
        return tabs
    }
}

private extension AXUIElement {
    func read<T>(_ attribute: String) -> T? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &ref) == .success else { return nil }
        return ref as? T
    }

    func isActive(in target: TabApplication) -> Bool {
        if target.isEditor, let classes: [String] = read("AXDOMClassList") {
            return classes.contains("active")
        }
        return read(kAXSelectedAttribute) ?? read(kAXValueAttribute) ?? false
    }

    var isTabControl: Bool {
        let role: String? = read(kAXRoleAttribute)
        return role == kAXRadioButtonRole || role == "AXTab" || read(kAXSubroleAttribute) == "AXTabButton"
    }

    var tabLabel: String? {
        for attribute in [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute] {
            if let value: String = read(attribute), !value.isEmpty { return value }
        }
        return nil
    }
}
