import Foundation

enum TabApplication: String, CaseIterable {
    case code = "com.microsoft.VSCode"
    case cursor = "com.todesktop.230313mzl4w4u92"
    case finder = "com.apple.finder"
    case firefox = "org.mozilla.firefox"
    case iterm = "com.googlecode.iterm2"
    case ghostty = "com.mitchellh.ghostty"
    case figma = "com.figma.Desktop"
    case notion = "notion.id"

    var name: String {
        switch self {
        case .code: return "VS Code"
        case .cursor: return "Cursor"
        case .finder: return "Finder"
        case .firefox: return "Firefox"
        case .iterm: return "iTerm2"
        case .ghostty: return "Ghostty"
        case .figma: return "Figma"
        case .notion: return "Notion"
        }
    }

    var isEditor: Bool { self == .code || self == .cursor }
    var usesElectron: Bool { isEditor || self == .figma || self == .notion }
    var preference: String { "settings.tabs." + rawValue }

    // With no project open, the entire window title is just the current
    // filename. Including that in every tab key breaks pins on each switch.
    func projectName(windowTitle: String) -> String? {
        guard isEditor, windowTitle.contains(" — ") else { return nil }
        return RecencyKey.titleStem(windowTitle, bundleID: rawValue)
    }

    func shouldDescend(role: String, insideWebArea: Bool) -> Bool {
        switch role {
        case "AXWebArea": return usesElectron && !insideWebArea
        case "AXWindow", "AXGroup", "AXSplitGroup", "AXScrollArea", "AXToolbar",
             "AXTabGroup", "AXLayoutArea", "AXList", "AXRadioGroup", "AXTabBar":
            return true
        default: return false
        }
    }

    // VS Code also labels its bottom panel (Problems, Output, etc.) a tablist.
    func acceptsGroup(classes: [String]) -> Bool {
        !isEditor || classes.contains("tabs-container")
    }
}
