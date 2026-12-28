import Foundation

struct PaletteLayout: Equatable {
    static let columns = 4
    static let spacing: CGFloat = 12
    static let gridPadding: CGFloat = 16
    static let cellPadding: CGFloat = 7
    static let captionHeight: CGFloat = 34
    static let captionGap: CGFloat = 8
    static let thumbnailAspect: CGFloat = 0.625
    static let headerHeight: CGFloat = 60
    static let footerHeight: CGFloat = 44
    static let noticeHeight: CGFloat = 26
    static let cornerRadius: CGFloat = 20

    let count: Int
    let filtering: Bool
    let showsNotice: Bool

    var single: Bool { filtering && count == 1 }

    static func thumbnailWidth(forPanelWidth width: CGFloat) -> CGFloat {
        let usable = width - gridPadding * 2 - spacing * CGFloat(columns - 1)
        return max(80, usable / CGFloat(columns) - cellPadding * 2)
    }

    func previewWidth(forPanelWidth width: CGFloat) -> CGFloat {
        single ? min(320, width * 0.26) : Self.thumbnailWidth(forPanelWidth: width)
    }

    // A search can temporarily shorten the panel. Keep its top edge and
    // the user's preferred unfiltered height independent of result count.
    func frame(from frame: CGRect, preferredHeight: CGFloat) -> CGRect {
        let height = filtering ? min(preferredHeight, contentHeight(width: frame.width)) : preferredHeight
        return CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
    }

    private func contentHeight(width: CGFloat) -> CGFloat {
        let chrome = Self.headerHeight + Self.footerHeight + 2 + (showsNotice ? Self.noticeHeight : 0)
        guard count > 0 else { return chrome + 96 }
        let rows = CGFloat((count + Self.columns - 1) / Self.columns)
        let preview = ceil(previewWidth(forPanelWidth: width) * Self.thumbnailAspect)
        let caption = single ? 0 : Self.captionHeight + Self.captionGap
        let rowHeight = preview + caption + Self.cellPadding * 2
        return chrome + Self.gridPadding * 2 + rows * rowHeight + (rows - 1) * Self.spacing
    }
}
