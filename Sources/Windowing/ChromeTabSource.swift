import AppKit
import Foundation
import OSLog

enum ChromiumBrowser: String {
    case chrome, brave, edge

    var name: String {
        switch self {
        case .chrome: return "Google Chrome"
        case .brave: return "Brave Browser"
        case .edge: return "Microsoft Edge"
        }
    }

    var bundleID: String {
        switch self {
        case .chrome: return "com.google.Chrome"
        case .brave: return "com.brave.Browser"
        case .edge: return "com.microsoft.edgemac"
        }
    }

    var preference: String { "settings.tabs." + bundleID }
}

actor ChromeTabSource: SwitchItemSource {
    let browser: ChromiumBrowser

    init(browser: ChromiumBrowser = .chrome) {
        self.browser = browser
    }

    private static let logger = Logger(subsystem: "com.mattmilliken.switchboard", category: "ChromeTabSource")
    private var cache: [SwitchItem] = []
    private var lastFetch: Date = .distantPast
    private let cacheTTL: TimeInterval = 30

    func snapshot() async -> [SwitchItem] {
        guard isRunning else { return [] }
        if !cache.isEmpty && Date().timeIntervalSince(lastFetch) < cacheTTL {
            return cache
        }
        await fetchAndCache()
        return cache
    }

    func freshSnapshot() async -> [SwitchItem] {
        guard isRunning else { return [] }
        // Skip when snapshot() just fetched (cold cache) — nothing to refresh.
        if Date().timeIntervalSince(lastFetch) < 1 { return cache }
        await fetchAndCache()
        return cache
    }

    // MARK: Activation

    // Tab-id-first: cached indexes go stale within seconds when tabs are
    // opened/closed/reordered, and a stale index usually still resolves —
    // silently selecting the wrong tab. Tab ids are stable for the session
    // (even across window drags), so resolve the id live and derive the
    // index at activation time. `activate` runs LAST: running it first
    // fronts whichever Chrome window was already on top.
    @discardableResult
    static func activate(browser: ChromiumBrowser, tabID: Int?, windowID: Int, tabIndex: Int, tabTitle: String) -> Bool {
        // Two AppleScript landmines here: Chrome returns ids as TEXT, so a
        // bare `id of t is 123` (text vs integer) never matches; and
        // `index of t` on a loop reference errors outright. Fetch each
        // window's id list in one event and derive the index positionally.
        let idLookup = tabID.map { """
            repeat with w in windows
                try
                    set idList to id of every tab of w
                    repeat with i from 1 to count of idList
                        if ((item i of idList) as text) is "\($0)" then
                            -- capture before reordering: `w` is positional and
                            -- re-resolves to a different window after set index
                            set matchedWindowID to (id of w as text)
                            set active tab index of w to i
                            set index of w to 1
                            activate
                            return "ok:id:" & matchedWindowID
                        end if
                    end repeat
                end try
            end repeat
        """ } ?? ""

        let script = """
        tell application id "\(browser.bundleID)"
        \(idLookup)
            repeat with w in windows
                if (id of w as text) is "\(windowID)" then
                    if \(tabIndex) is not greater than (count of tabs of w) then
                        set active tab index of w to \(tabIndex)
                    end if
                    set index of w to 1
                    activate
                    return "ok:index-fallback"
                end if
            end repeat
            return "not-found"
        end tell
        """

        var err: NSDictionary?
        let result = AppleScriptRunner.run(script, error: &err)
        if let err {
            logger.error("Chromium activation failed: \(String(describing: err), privacy: .public)")
            return false
        }

        let marker = result?.stringValue ?? "nil"
        switch marker {
        case let m where m.hasPrefix("ok:id"):
            logger.debug("Chromium activation result: \(marker, privacy: .public)")
        case "ok:index-fallback":
            logger.info("Chromium tab id lookup missed; fell back to cached window/index")
        default:
            logger.error("Chromium activation could not find tab or window: \(marker, privacy: .public)")
            return false
        }

        // `set index of w to 1` often fails to actually raise the window in
        // Chrome; finish the job over AX (permission we already hold).
        raiseWindowViaAX(bundleID: browser.bundleID, titlePrefix: tabTitle)
        return true
    }

    private static func raiseWindowViaAX(bundleID: String, titlePrefix: String) {
        guard let app = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == bundleID }) else { return }
        defer { app.activate(options: []) }

        guard !titlePrefix.isEmpty else { return }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return }

        for window in windows {
            var titleRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRef) == .success,
                  let title = titleRef as? String,
                  title.hasPrefix(titlePrefix) else { continue }
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            return
        }
    }

    // MARK: Startup permission warm-up

    // Call once at app startup (on main thread) so the "Switchboard wants to
    // control Google Chrome" dialog appears clearly before the palette opens.
    static func requestAutomationPermission() {
        var err: NSDictionary?
        AppleScriptRunner.run("if application \"Google Chrome\" is running then tell application \"Google Chrome\" to return name", error: &err)
    }

    // MARK: Private

    private func fetchAndCache() async {
        // ASCII 30 = Record Separator, ASCII 31 = Unit Separator.
        // Neither can appear in tab titles or URLs, so parsing is unambiguous.
        let script = """
        tell application id "\(browser.bundleID)"
            set rs to (ASCII character 30)
            set us to (ASCII character 31)
            set output to ""
            -- Whole-window list reads: one Apple Event per property per
            -- window, instead of three round-trips per tab.
            repeat with w in windows
                try
                    set wid to id of w
                    set activeIdx to active tab index of w
                    set idList to id of every tab of w
                    set titleList to title of every tab of w
                    set urlList to URL of every tab of w
                    repeat with tabIndex from 1 to count of idList
                        try
                            set output to output & wid & us & tabIndex & us & (item tabIndex of idList) & us & (item tabIndex of titleList) & us & (item tabIndex of urlList) & us & ((tabIndex is activeIdx) as text) & rs
                        end try
                    end repeat
                end try
            end repeat
            return output
        end tell
        """
        var err: NSDictionary?
        let result = AppleScriptRunner.run(script, error: &err)
        guard err == nil, let raw = result?.stringValue else {
            cache = []
            return
        }

        let icon = browserIcon
        let rs = "\u{1E}"
        let us = "\u{1F}"
        cache = raw
            .components(separatedBy: rs)
            .compactMap { record -> SwitchItem? in
                let fields = record.components(separatedBy: us)
                guard fields.count >= 6,
                      let wid = Int(fields[0]),
                      let tabIndex = Int(fields[1]),
                      let tid = Int(fields[2]) else { return nil }
                let title = fields[3]
                let url   = fields[4]
                let isActiveTab = fields[5] == "true"
                let display = title.isEmpty ? url : title
                guard !display.isEmpty else { return nil }
                return SwitchItem(
                    id: "tab:\(browser.rawValue):\(wid):\(tabIndex):\(tid)",
                    kind: .browserTab,
                    appName: browser == .chrome ? "Chrome" : browser.name,
                    appBundleID: browser.bundleID,
                    title: display,
                    icon: icon,
                    pid: nil,
                    axWindow: nil,
                    recencyKey: RecencyKey.tab(browser: browser.rawValue, url: url, fallback: "tab:\(browser.rawValue):\(tid)"),
                    subtitle: URL(string: url)?.host,
                    isActiveTab: isActiveTab
                )
            }
        Self.logger.debug("Loaded \(self.cache.count) \(self.browser.name) tabs")
        lastFetch = Date()
    }

    private var isRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == browser.bundleID
        }
    }

    private var browserIcon: NSImage? {
        NSWorkspace.shared.runningApplications
            .first { $0.bundleIdentifier == browser.bundleID }?
            .icon
    }
}
