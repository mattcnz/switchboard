import XCTest

@MainActor
final class PaletteFeaturesTests: XCTestCase {
    private func window(_ id: String, key: String? = nil, bundle: String? = nil) -> SwitchItem {
        SwitchItem(id: id, kind: .window, appName: "Example", appBundleID: bundle, title: id,
                   icon: nil, pid: nil, axWindow: nil, recencyKey: key)
    }

    func testCycleSkipsCurrentAndClosedWindowsAndWraps() {
        var cycle = RecentWindowCycle(history: ["present", "closed", "code", "terminal"])
        let live = ["present": window("present"), "code": window("code"), "terminal": window("terminal")]
        XCTAssertEqual(cycle.next { live[$0] }?.id, "code")
        XCTAssertEqual(cycle.next { live[$0] }?.id, "terminal")
        XCTAssertEqual(cycle.next { live[$0] }?.id, "code")
        XCTAssertNil(cycle.next { _ in nil })
    }

    func testTapSwitchesBackAfterFocusChanges() {
        var first = RecentWindowCycle(history: ["one", "two"])
        XCTAssertEqual(first.next { window($0) }?.id, "two")
        var second = RecentWindowCycle(history: ["two", "one"])
        XCTAssertEqual(second.next { window($0) }?.id, "one")
        var single = RecentWindowCycle(history: ["one"])
        XCTAssertNil(single.next { window($0) })
    }

    func testPinsPreserveRecencyOrderAndDoNotOverrideTypedSearch() {
        let items = SearchIndex.shared.prepare([window("code"), window("notes"), window("mail")])
        let context = RankingContext(frecency: [:], queryChoices: [:],
                                     mruRanks: ["notes": 1, "mail": 2], currentWindowID: "code")
        let favorites = ["mail": Favorite(pinned: true)]
        XCTAssertEqual(PaletteQuery("").rank(items, favorites: favorites, context: context).map(\.id),
                       ["mail", "notes", "code"])
        XCTAssertEqual(PaletteQuery("notes").rank(items, favorites: favorites, context: context).map(\.id),
                       ["notes"])
    }

    func testTagEditingTrimsAndDeduplicates() {
        XCTAssertEqual(Favorite.parseTags(" #Work, #Swift  work #client-one"), ["work", "swift", "client-one"])
        XCTAssertEqual(Favorite.parseTags("  # ,"), [])
    }

    func testTagFiltersCombineWithFuzzySearch() {
        let items = SearchIndex.shared.prepare([window("Terminal"), window("Notes"), window("Terraform")])
        let favorites = ["Terminal": Favorite(tags: ["work", "release"]), "Notes": Favorite(tags: ["work"])]
        let query = PaletteQuery("#WORK trm #release")
        XCTAssertEqual(query.text, "trm")
        XCTAssertEqual(query.rank(items, favorites: favorites, context: .empty).map(\.id), ["Terminal"])
        XCTAssertEqual(PaletteQuery("#").rank(items, favorites: favorites, context: .empty).map(\.id),
                       ["Terminal", "Notes"])
        XCTAssertEqual(PaletteQuery("#missing").rank(items, favorites: favorites, context: .empty), [])
    }

    func testFavoritesSurviveReopeningAndCanBeCleared() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let favorite = Favorite(pinned: true, tags: ["work"])
        FavoritesStore(defaults: defaults).set(favorite, for: window("one", key: "project"))
        let reopened = window("two", key: "project")
        let store = FavoritesStore(defaults: defaults)
        XCTAssertEqual(store.favorite(for: reopened), favorite)
        store.set(Favorite(), for: reopened)
        XCTAssertEqual(FavoritesStore(defaults: defaults).favorite(for: reopened), Favorite())
    }

    func testSessionWindowIDsAreNotReusedAfterRestart() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let chrome = window("window-7", bundle: "com.google.Chrome")
        let store = FavoritesStore(defaults: defaults)
        store.set(Favorite(pinned: true), for: chrome)
        XCTAssertTrue(store.favorite(for: chrome).pinned)
        XCTAssertFalse(FavoritesStore(defaults: defaults).favorite(for: chrome).pinned)
    }

    func testEditorTabIdentityIgnoresActiveFilename() {
        XCTAssertNil(TabApplication.code.projectName(windowTitle: "Login.swift"))
        XCTAssertEqual(TabApplication.code.projectName(windowTitle: "Login.swift — Example"), "Example")
        XCTAssertEqual(TabApplication.cursor.projectName(windowTitle: "App.swift — Example"), "Example")
    }

    func testEditorSkipsSidebarAndEmbeddedDocuments() {
        XCTAssertTrue(TabApplication.code.acceptsGroup(classes: ["tabs-container"]))
        XCTAssertFalse(TabApplication.cursor.acceptsGroup(classes: ["actions-container"]))
        XCTAssertTrue(TabApplication.code.shouldDescend(role: "AXWebArea", insideWebArea: false))
        XCTAssertFalse(TabApplication.code.shouldDescend(role: "AXWebArea", insideWebArea: true))
        XCTAssertFalse(TabApplication.firefox.shouldDescend(role: "AXWebArea", insideWebArea: false))
    }
}
