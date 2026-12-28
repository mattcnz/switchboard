import SwiftUI
import CoreGraphics

struct SwitchItemCell: View, Equatable {
    let item: SwitchItem
    let cgWindowID: CGWindowID?
    let isSelected: Bool
    let single: Bool
    let favorite: Favorite
    // The live query, so matched title characters can be emphasised.
    let query: String
    let previewsEnabled: Bool
    let captureWidth: CGFloat
    let provider: WindowThumbnailProvider

    // Per-cell state on purpose: a shared @Published dictionary would
    // invalidate every cell each time any single thumbnail arrived.
    @State private var thumbnail: NSImage?
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item.id == rhs.item.id
            && lhs.item.title == rhs.item.title
            && lhs.item.subtitle == rhs.item.subtitle
            && lhs.favorite == rhs.favorite
            && lhs.cgWindowID == rhs.cgWindowID
            && lhs.single == rhs.single
            && lhs.isSelected == rhs.isSelected
            && lhs.query == rhs.query
            && lhs.previewsEnabled == rhs.previewsEnabled
            && lhs.captureWidth == rhs.captureWidth
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        let stack = single ? AnyLayout(HStackLayout(spacing: 18)) :
            AnyLayout(VStackLayout(alignment: .leading, spacing: PaletteLayout.captionGap))
        stack {
            thumbnailBox
                .frame(width: single ? captureWidth : nil)
            caption
        }
        .padding(PaletteLayout.cellPadding)
        .background {
            shape.fill(isSelected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(hovered ? 0.05 : 0))
                .shadow(color: .accentColor.opacity(isSelected ? 0.14 : 0), radius: 6, y: 2)
        }
        .overlay {
            shape.strokeBorder(Color.accentColor.opacity(isSelected ? 1 : 0), lineWidth: 1.5)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.12, bounce: 0.08), value: isSelected)
        .contentShape(shape)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .task(id: taskKey) {
            guard previewsEnabled, let cgWindowID else {
                thumbnail = nil
                return
            }
            let image = await provider.thumbnail(
                for: cgWindowID, width: captureWidth, priority: isSelected
            )
            if !Task.isCancelled { thumbnail = image }
        }
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: single ? 4 : 2) {
            Text(highlightedTitle)
                .font(.system(size: single ? 16 : 13, weight: .medium))
                .lineLimit(single ? 2 : 1)
                .foregroundStyle(.primary)
            Text(detailText)
                .font(.system(size: single ? 13 : 11))
                .foregroundStyle(Color.primary.opacity(0.68))
                .lineLimit(1)
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: single ? nil : PaletteLayout.captionHeight, alignment: .center)
        .help(item.displayTitle + " · " + detailText)
    }

    private var highlightedTitle: AttributedString {
        let title = item.displayTitle
        var attributed = AttributedString(title)
        let offsets = FuzzySearch.highlightOffsets(in: title, query: query)
        guard !offsets.isEmpty else { return attributed }
        var index = attributed.startIndex
        for offset in 0..<title.count {
            let next = attributed.characters.index(after: index)
            if offsets.contains(offset) {
                attributed[index..<next].inlinePresentationIntent = .stronglyEmphasized
                attributed[index..<next].foregroundColor = .paletteAccent
            }
            index = next
        }
        return attributed
    }

    // Re-request when the window changes, when this cell becomes selected
    // (selection jumps the capture queue), or when the panel is resized
    // enough to want a different capture resolution.
    private var taskKey: String {
        "\(cgWindowID.map(String.init) ?? "-"):\(isSelected):\(Int(captureWidth))"
    }

    private var thumbnailBox: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return shape
            .fill(Color.primary.opacity(scheme == .dark ? 0.07 : 0.045))
            .aspectRatio(1 / PaletteLayout.thumbnailAspect, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else if let icon = item.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 44, height: 44)
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75) }
            .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.12), radius: 2, y: 1)
            .overlay(alignment: .topTrailing) {
                if let badge = badgeText {
                    Text(badge)
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.regularMaterial, in: Capsule())
                        .padding(5)
                }
            }
            .overlay(alignment: .topLeading) {
                if favorite.pinned {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                        .padding(5)
                        .background(.regularMaterial, in: Circle())
                        .padding(5)
                        .accessibilityLabel("Pinned")
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: thumbnail != nil)
    }

    private var badgeText: String? {
        if item.subtitle == "Minimized" { return "Minimized" }
        if item.kind == .browserTab { return "Tab" }
        return nil
    }

    private var detailText: String {
        if let subtitle = item.subtitle, !subtitle.isEmpty, subtitle != "Minimized" {
            return "\(item.appName) — \(subtitle)"
        }
        return item.appName
    }
}

extension Color {
    // Pull the accent toward the label colour so small text stays legible
    // on both the tinted selection and the tag backgrounds.
    static var paletteAccent: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor.controlAccentColor.blended(withFraction: 0.30, of: dark ? .white : .black)
                ?? .controlAccentColor
        })
    }
}
