import Foundation

struct RecentWindowCycle {
    private var ids: [String]
    private var index = 0

    init(history: [String]) {
        ids = Array(history.dropFirst())
    }

    mutating func next(resolve: (String) -> SwitchItem?) -> SwitchItem? {
        while !ids.isEmpty {
            index %= ids.count
            if let item = resolve(ids[index]) {
                index += 1
                return item
            }
            ids.remove(at: index)
        }
        return nil
    }
}
