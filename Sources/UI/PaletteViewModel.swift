import SwiftUI
import OSLog

// ViewModel for the palette.
@MainActor
final class PaletteViewModel: ObservableObject {
    private let logger = Logger(subsystem: "com.mattmilliken.switchboard", category: "PaletteViewModel")
    @Published var query: String = "" {
        didSet { updateFiltered() }
    }
    @Published private(set) var allItems: [SwitchItem] = []
    @Published private(set) var filteredItems: [SwitchItem] = []
    @Published var selectedIndex: Int = 0
    @Published private(set) var thumbnailIDs: [String: CGWindowID] = [:]

    @Published private(set) var isLoading = true
    @Published var tagInput = ""
    @Published private(set) var editingTagsFor: SwitchItem?
    private(set) var favorites: [String: Favorite] = [:]
    private(set) var search = PaletteQuery("")
    private let sources: [any SwitchItemSource]
    let onActivate: (SwitchItem) -> Void
    private var prepared: [PreparedItem] = []
    // Snapshotted once per open. The panel is non-activating, so focus can't
    // change while it's up — reading this live would be wrong, not just slow.
    private let context: RankingContext

    var selectedItem: SwitchItem? {
        filteredItems.indices.contains(selectedIndex) ? filteredItems[selectedIndex] : nil
    }

    var selectedItemID: String? { selectedItem?.id }

    func togglePin() {
        guard let item = selectedItem, editingTagsFor == nil else { return }
        var favorite = favorites[item.id] ?? Favorite()
        favorite.pinned.toggle()
        save(favorite, for: item)
    }

    func editTags() {
        guard let item = selectedItem, editingTagsFor == nil else { return }
        tagInput = favorites[item.id]?.tagList ?? ""
        editingTagsFor = item
    }

    func finishEditingTags(saveChanges: Bool) {
        guard let item = editingTagsFor else { return }
        editingTagsFor = nil
        guard saveChanges else { return }
        var favorite = FavoritesStore.shared.favorite(for: item)
        favorite.tags = Favorite.parseTags(tagInput)
        save(favorite, for: item)
    }

    private func save(_ favorite: Favorite, for item: SwitchItem) {
        FavoritesStore.shared.set(favorite, for: item)
        refreshFavorites()
        updateFiltered()
        select(id: item.id)
    }

    private func refreshFavorites() {
        favorites = Dictionary(uniqueKeysWithValues: allItems.map {
            ($0.id, FavoritesStore.shared.favorite(for: $0))
        })
    }

    init(sources: [any SwitchItemSource], onActivate: @escaping (SwitchItem) -> Void) {
        self.sources = sources
        self.onActivate = onActivate
        self.context = RankingContext(
            frecency: RecentsStore.frecencyScores(),
            queryChoices: RecentsStore.allQueryChoices(),
            mruRanks: FocusTracker.shared.mruRanks,
            currentWindowID: FocusTracker.shared.currentWindowID
        )
    }

    func loadItems() async {
        defer { isLoading = false }
        var itemsBySource: [Int: [SwitchItem]] = [:]

        func merged() -> [SwitchItem] {
            var seenIDs = Set<String>()
            return sources.indices
                .flatMap { itemsBySource[$0] ?? [] }
                .filter { seenIDs.insert($0.id).inserted }
        }

        // Phase 1: cached snapshots render instantly, applied per source so
        // results appear progressively. Phase 2: fresh data lands in one
        // atomic apply, so stale entries never outlive one palette open.
        for phase in [true, false] {
            guard !Task.isCancelled else { return }
            await withTaskGroup(of: (Int, [SwitchItem]).self) { group in
                for (index, source) in sources.enumerated() {
                    group.addTask {
                        (index, phase ? await source.snapshot() : await source.freshSnapshot())
                    }
                }
                for await (index, items) in group {
                    itemsBySource[index] = items
                    if phase { applyItems(merged()) }
                }
            }
            if !phase { applyItems(merged()) }
        }
    }

    private func applyItems(_ items: [SwitchItem]) {
        // Phase 2 usually returns exactly what phase 1 did; re-filtering that
        // is pure waste, and it would stomp the selection mid-typing.
        guard !items.elementsEqual(allItems, by: { lhs, rhs in
            lhs.id == rhs.id && lhs.title == rhs.title && lhs.subtitle == rhs.subtitle &&
            lhs.recencyKey == rhs.recencyKey && lhs.isActiveTab == rhs.isActiveTab
        }) else { return }
        let previousSelection = selectedIndex == 0 ? nil : selectedItemID
        allItems = items
        refreshFavorites()
        prepared = SearchIndex.shared.prepare(items)
        thumbnailIDs = ThumbnailResolver.map(items)
        updateFiltered()
        if let previousSelection { select(id: previousSelection) }
    }

    // Grid navigation: ←/→ step one cell, ↑/↓ jump a row. Clamped, no wrap.
    func moveLeft() {
        guard !filteredItems.isEmpty else { return }
        selectedIndex = max(0, selectedIndex - 1)
    }

    func moveRight() {
        guard !filteredItems.isEmpty else { return }
        selectedIndex = min(filteredItems.count - 1, selectedIndex + 1)
    }

    func moveUp() {
        guard !filteredItems.isEmpty else { return }
        selectedIndex = max(0, selectedIndex - PaletteLayout.columns)
    }

    func moveDown() {
        guard !filteredItems.isEmpty else { return }
        let next = selectedIndex + PaletteLayout.columns
        // From a partial last row, land on the final item rather than nothing.
        selectedIndex = next < filteredItems.count ? next : filteredItems.count - 1
    }

    func activateSelected() {
        guard selectedIndex < filteredItems.count else { return }
        let item = filteredItems[selectedIndex]
        let normalizedQuery = FuzzySearch.normalize(search.text)
        if !normalizedQuery.isEmpty {
            RecentsStore.recordQueryChoice(query: normalizedQuery, key: item.recencyKey)
        }
        onActivate(item)
    }

    func select(id: String) {
        guard let index = filteredItems.firstIndex(where: { $0.id == id }) else { return }
        selectedIndex = index
    }

    private func updateFiltered() {
        let start = DispatchTime.now()
        search = PaletteQuery(query)
        filteredItems = search.rank(prepared, favorites: favorites, context: context)
        // @Published has no equality check; assigning 0 to an already-0 index
        // costs a second full body evaluation.
        if selectedIndex != 0 { selectedIndex = 0 }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
        logger.debug("filter items=\(self.prepared.count) matches=\(self.filteredItems.count) \(ms, format: .fixed(precision: 2))ms")
    }
}
