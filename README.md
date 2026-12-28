# Switchboard

A keyboard-driven window switcher for macOS. Press Option + Space, type part of a window or tab title, then press Return to switch.

## Shortcuts

| Shortcut | Action |
|---|---|
| Option + Space | Search windows and tabs |
| Option + Tab | Switch to the previous window |
| Hold Option and repeat Tab | Cycle through recently focused windows. Release Option to switch or press Esc in the preview to cancel |
| Command + P | Pin or unpin the selected result |
| Command + T | Edit tags on the selected result. Return saves and Esc cancels |
| Arrow keys | Select a result |

Both global shortcuts can be changed or cleared in Settings. Quick switching uses the windows you’ve focused since starting Switchboard. It skips the current window and ignores pins.

## Features

- **Universal search** — fuzzy-matches by app name and window title across all your open windows
- **Tab search** — Chrome, Safari and Terminal tabs appear alongside open windows
- **Additional tabs** — enable Brave, Edge, VS Code, Cursor, Finder, Firefox, iTerm2, Ghostty, Figma or Notion individually in Settings. Accessibility-based support is experimental and depends on which tab controls each app exposes
- **Favourites** — pinned items come first when the search field is empty
- **Project tags** — add tags separated by spaces or commas. Search for `#work`, combine tags with `#work #release`, or narrow by title with `#work login`. Type `#` to see all tagged results. Clear the tag field and press Return to remove tags
- **Live window previews** — see a thumbnail of each window before you switch
- **Recency-aware ranking** — windows and tabs you actually use rise to the top over time

Pins and tags apply to open items. Switchboard remembers them when it can match the same URL, project or title again. Identical matches share tags and pins. Browser and terminal windows with temporary IDs and Terminal.app tabs keep their favourites for the current Switchboard session.

## Privacy

Switchboard makes no network calls. There is no telemetry, no analytics, no update-checker phoning home — the binary is entirely local-only. Search and ranking run on your Mac. Local preferences store recent selections, including search terms and identifiers derived from titles and URLs. Saved pins and tags use hashed identifiers.

## Permissions

Switchboard asks for a few macOS permissions on first launch. Each one maps to a specific feature — you can decline any of them and the rest of the app still works:

| Permission | Why |
|---|---|
| **Accessibility** | Lists and focuses windows and reads supported tab bars. Opting into Firefox or Electron apps can enable their accessibility trees |
| **Automation** (Apple Events) | Reads and switches tabs in Chrome, Safari, Terminal, Brave and Edge |
| **Screen Recording** | Generates the live window preview thumbnails |

## Installation

1. Download the latest `Switchboard.dmg` from [Releases](../../releases)
2. Open the DMG and drag Switchboard into `/Applications`
3. Launch it and look for the grid icon in the menu bar. Switchboard has no Dock icon
4. Grant permissions when prompted
5. Press `Option + Space` to open the palette

Switchboard is signed with a Developer ID certificate and notarized by Apple, so Gatekeeper should let it run without extra steps.

## Building from source

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
make run     # generates the Xcode project, builds Debug, launches it
make build   # build only
make logs    # stream the app's unified-logging output
```

Release builds (Developer ID signing, notarization, DMG packaging) are also driven by the `Makefile`, but require your own Developer ID certificate and notarization credentials — see the comments in [`Makefile`](Makefile).

## Stack

Swift + SwiftUI + AppKit, targeting macOS 14+. The only external dependency is [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus (MIT licensed) for global hotkey registration.

## License

MIT — see [LICENSE](LICENSE).
