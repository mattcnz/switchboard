import SwiftUI

struct CommandPaletteView: View {
    @ObservedObject var viewModel: PaletteViewModel
    @ObservedObject var screenPermission: ScreenRecordingPermissionManager
    @ObservedObject var metrics: PaletteMetrics
    let previewsRequested: Bool
    let thumbnailProvider: WindowThumbnailProvider
    let onDismiss: () -> Void
    let onLayout: (PaletteLayout) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var layout: PaletteLayout {
        PaletteLayout(
            count: viewModel.filteredItems.count,
            filtering: !viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            showsNotice: previewsRequested && !previewsEnabled
        )
    }

    private var previewsEnabled: Bool {
        previewsRequested && screenPermission.isGranted && !screenPermission.needsRelaunch
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 18, weight: .medium))
                if let item = viewModel.editingTagsFor {
                    Text(item.displayTitle).lineLimit(1).frame(maxWidth: 160)
                    SearchField(
                        editingTags: true, placeholder: "Tags separated by spaces…",
                        text: $viewModel.tagInput,
                        onUpArrow: {}, onDownArrow: {}, onLeftArrow: {}, onRightArrow: {},
                        onReturn: { viewModel.finishEditingTags(saveChanges: true) },
                        onEscape: { viewModel.finishEditingTags(saveChanges: false) }
                    )
                    .frame(height: 26)
                } else {
                    SearchField(
                        text: $viewModel.query,
                        onUpArrow: { viewModel.moveUp() },
                        onDownArrow: { viewModel.moveDown() },
                        onLeftArrow: { viewModel.moveLeft() },
                        onRightArrow: { viewModel.moveRight() },
                        onReturn: { viewModel.activateSelected() },
                        onEscape: { onDismiss() }
                    )
                    .frame(height: 26)
                }

                Button {
                    onDismiss()
                    SettingsWindow.show()
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundColor(.secondary)
                        .font(.system(size: 16, weight: .medium))
                }
                .buttonStyle(.plain)
                .help("Open Settings")
            }
            .padding(.horizontal, 20)
            .frame(height: PaletteLayout.headerHeight)

            separator

            resultsGrid
                .allowsHitTesting(viewModel.editingTagsFor == nil)

            separator
            controls

            if layout.showsNotice {
                // Not a button: the panel hides on resignKey, so anything
                // clickable here would dismiss itself. Settings and the menu
                // bar carry the actionable version.
                Text(screenPermission.needsRelaunch
                     ? "Relaunch Switchboard to enable previews (menu bar → Relaunch)"
                     : "Previews need Screen Recording access — enable it in Settings")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(height: PaletteLayout.noticeHeight)
                    .frame(maxWidth: .infinity)
            }
        }
        .background {
            let tint = scheme == .dark
                ? Color(red: 0.13, green: 0.14, blue: 0.17)
                : Color(red: 0.97, green: 0.98, blue: 0.995)
            tint.opacity(reduceTransparency ? 1 : 0.90)
                .background(.regularMaterial)
                .overlay {
                    LinearGradient(colors: [Color.accentColor.opacity(0.055), .clear, .clear],
                                   startPoint: .topTrailing, endPoint: .bottomLeading)
                }
        }
        .clipShape(panelShape)
        .overlay { panelShape.strokeBorder(.primary.opacity(0.12), lineWidth: 1) }
        .scaleEffect(appeared || reduceMotion ? 1 : 0.98, anchor: .top)
        .opacity(appeared || reduceMotion ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 0.12)) { appeared = true } }
        .onChange(of: layout) { _, layout in onLayout(layout) }
    }

    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PaletteLayout.cornerRadius, style: .continuous)
    }

    private var separator: some View {
        Color.primary.opacity(0.09).frame(height: 1)
    }

    private var controls: some View {
        HStack(spacing: 18) {
            if viewModel.editingTagsFor != nil {
                Text("Separate tags with spaces. Clear all to remove.")
                Spacer()
                action("Cancel", key: "Esc") { viewModel.finishEditingTags(saveChanges: false) }
                action("Save", key: "↩") { viewModel.finishEditingTags(saveChanges: true) }
            } else {
                let favorite = viewModel.selectedItemID.flatMap { viewModel.favorites[$0] } ?? Favorite()
                if !favorite.tags.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(favorite.tags.prefix(3), id: \.self) { tag in
                            Button("#" + tag) { viewModel.query = "#" + tag }
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .foregroundStyle(Color.paletteAccent)
                                .background(Color.accentColor.opacity(0.11), in: Capsule())
                                .help("Show #" + tag)
                        }
                        if favorite.tags.count > 3 { Text("+\(favorite.tags.count - 3)") }
                    }
                    .help(favorite.tagList)
                }
                Spacer(minLength: 0)
                action(favorite.pinned ? "Unpin" : "Pin", key: "⌘P") { viewModel.togglePin() }
                action("Tags", key: "⌘T") { viewModel.editTags() }
                Text(layout.count == 1 ? "1 result" : "\(layout.count) results")
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(Color.primary.opacity(0.68))
        .padding(.horizontal, 20)
        .frame(height: PaletteLayout.footerHeight)
    }

    private func action(_ title: String, key: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 6) {
                Text(title)
                Text(key)
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 5)
                    .frame(height: 19)
                    .background(Color.primary.opacity(0.075), in: RoundedRectangle(cornerRadius: 5))
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .disabled(viewModel.selectedItemID == nil && viewModel.editingTagsFor == nil)
    }

    @ViewBuilder
    private var resultsGrid: some View {
        if viewModel.isLoading && viewModel.allItems.isEmpty && viewModel.query.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text("Loading windows…").foregroundColor(.secondary)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.filteredItems.isEmpty {
            Text("No matches")
                .foregroundColor(.secondary)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible(), spacing: PaletteLayout.spacing),
                            count: layout.single ? 1 : PaletteLayout.columns
                        ),
                        spacing: PaletteLayout.spacing
                    ) {
                        ForEach(viewModel.filteredItems, id: \.id) { item in
                            SwitchItemCell(
                                item: item,
                                cgWindowID: viewModel.thumbnailIDs[item.id],
                                isSelected: item.id == viewModel.selectedItemID,
                                single: layout.single,
                                favorite: viewModel.favorites[item.id] ?? Favorite(),
                                query: viewModel.search.text,
                                previewsEnabled: previewsEnabled,
                                captureWidth: layout.previewWidth(forPanelWidth: metrics.panelWidth),
                                provider: thumbnailProvider
                            )
                            .equatable()
                            .id(item.id)
                            .onTapGesture {
                                viewModel.select(id: item.id)
                                viewModel.activateSelected()
                            }
                        }
                    }
                    .padding(PaletteLayout.gridPadding)
                }
                .onChange(of: viewModel.selectedItemID) { _, newID in
                    guard let newID else { return }
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.1)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
                .onChange(of: viewModel.query) { _, _ in
                    // Unanimated: this fires on every keystroke.
                    if let first = viewModel.filteredItems.first?.id {
                        proxy.scrollTo(first, anchor: .top)
                    }
                }
            }
        }
    }
}
