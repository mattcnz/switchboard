import Foundation
import CryptoKit

struct Favorite: Equatable {
    var pinned = false
    var tags: [String] = []

    static func parseTags(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.lowercased().split { $0.isWhitespace || $0 == "," || $0 == "#" }
            .map(String.init).filter { seen.insert($0).inserted }
    }

    var tagList: String { tags.map { "#" + $0 }.joined(separator: " ") }
}

struct PaletteQuery {
    let text: String
    let tags: [String]
    let taggedOnly: Bool

    init(_ raw: String) {
        let words = raw.split(whereSeparator: \.isWhitespace)
        let filters = words.filter { $0.hasPrefix("#") }
        text = words.filter { !$0.hasPrefix("#") }.joined(separator: " ")
        tags = Favorite.parseTags(filters.joined(separator: " "))
        taggedOnly = !filters.isEmpty
    }
}

@MainActor
final class FavoritesStore {
    static let shared = FavoritesStore()
    private let defaults: UserDefaults
    private let key = "palette.favorites"
    private var saved: [String: [String]]
    private var temporary: [String: Favorite] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.dictionary(forKey: key) as? [String: [String]] ?? [:]
    }

    // Avoid storing a permanent copy of raw URLs and titles. A bare "#"
    // is reserved for pin state and cannot be entered as a tag.
    private func persistentID(_ item: SwitchItem) -> String? {
        if item.kind == .window && RecencyKey.volatileTitleBundleIDs.contains(item.appBundleID ?? "") {
            return nil
        }
        if item.kind == .browserTab && item.axTab == nil && !item.recencyKey.contains(":url:") {
            return nil
        }
        return Data(SHA256.hash(data: Data(item.recencyKey.utf8))).base64EncodedString()
    }

    func favorite(for item: SwitchItem) -> Favorite {
        guard let id = persistentID(item) else { return temporary[item.recencyKey] ?? Favorite() }
        let values = saved[id] ?? []
        return Favorite(pinned: values.contains("#"), tags: values.filter { $0 != "#" })
    }

    func set(_ favorite: Favorite, for item: SwitchItem) {
        guard let id = persistentID(item) else {
            temporary[item.recencyKey] = favorite == Favorite() ? nil : favorite
            return
        }
        saved[id] = favorite == Favorite() ? nil : favorite.tags + (favorite.pinned ? ["#"] : [])
        defaults.set(saved, forKey: key)
    }
}

extension PaletteQuery {
    func rank(_ items: [PreparedItem], favorites: [String: Favorite], context: RankingContext) -> [SwitchItem] {
        let candidates = taggedOnly ? items.filter {
            guard let favorite = favorites[$0.item.id], !favorite.tags.isEmpty else { return false }
            return tags.allSatisfy(favorite.tags.contains)
        } : items
        let ranked = FuzzySearch.rank(candidates, query: text, context: context)
        guard text.isEmpty else { return ranked }
        var pins: [SwitchItem] = []
        var others: [SwitchItem] = []
        for item in ranked {
            if favorites[item.id]?.pinned == true {
                pins.append(item)
            } else {
                others.append(item)
            }
        }
        return pins + others
    }
}
