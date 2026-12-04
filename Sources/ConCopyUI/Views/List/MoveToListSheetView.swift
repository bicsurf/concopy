import AppKit
import ConCopyCore
import SwiftUI

public struct MoveToListSheetView: View {
    @ObservedObject public var viewModel: ClipboardViewModel
    @ObservedObject private var shortcutsManager = GlobalShortcutsManager.shared
    public let clip: ClipRecord
    @State private var eventMonitor: Any? = nil
    @State private var highlightedIndex: Int = 0

    public init(viewModel: ClipboardViewModel, clip: ClipRecord) {
        self.viewModel = viewModel
        self.clip = clip
    }

    /// Total selectable rows: All, Favorites, Snippet, plus all user lists.
    private var optionCount: Int {
        3 + viewModel.lists.count
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "folder.badge.gearshape")
                    .font(.title2)
                    .foregroundColor(ConCopyTheme.Accents.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Move to List")
                        .font(.headline)
                    Text(
                        "Click, ↑↓ to move, ↵ to confirm, or \(shortcutsManager.listModifierSymbol)A / \(shortcutsManager.listModifierSymbol)1..9, 0"
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }

            Divider().opacity(0.3)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 6) {
                        // Fixed option "No List (All)"
                        Button(action: {
                            viewModel.assignMovingClipToAll()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "tray")
                                    .frame(width: 16)
                                Text("No List (All)")
                                    .font(.system(size: 13, weight: clip.listId == nil ? .semibold : .regular))
                                Spacer()
                                PanelShortcutBadge(
                                    text: "A",
                                    modifier: shortcutsManager.listModifierSymbol,
                                    isSelected: clip.listId == nil
                                )
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                clip.listId == nil
                                    ? ConCopyTheme.Rows.selectedBackground
                                    : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                            .overlay {
                                if highlightedIndex == 0 {
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(ConCopyTheme.Rows.selectedBorder, lineWidth: 1.5)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .id(0)

                        // Option 1: Favorites
                        Button(action: {
                            viewModel.assignMovingClip(toOptionIndex: 1)
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: clip.isFavorite ? "star.slash" : "star.fill")
                                    .frame(width: 16)
                                    .foregroundColor(ConCopyTheme.Accents.star)
                                Text(clip.isFavorite ? "Remove from Favorites" : "Add to Favorites")
                                    .font(.system(size: 13))
                                Spacer()
                                PanelShortcutBadge(
                                    text: "1",
                                    modifier: shortcutsManager.listModifierSymbol,
                                    isSelected: clip.isFavorite
                                )
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                clip.isFavorite
                                    ? ConCopyTheme.Rows.selectedBackground
                                    : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                            .overlay {
                                if highlightedIndex == 1 {
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(ConCopyTheme.Rows.selectedBorder, lineWidth: 1.5)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .id(1)

                        // Option 2: Convert to Snippet
                        Button(action: {
                            viewModel.assignMovingClip(toOptionIndex: 2)
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "curlybraces")
                                    .frame(width: 16)
                                    .foregroundColor(ConCopyTheme.Accents.primary)
                                Text("Convert to Snippet...")
                                    .font(.system(size: 13))
                                Spacer()
                                PanelShortcutBadge(
                                    text: "2",
                                    modifier: shortcutsManager.listModifierSymbol,
                                    isSelected: false
                                )
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.clear, in: RoundedRectangle(cornerRadius: 6))
                            .overlay {
                                if highlightedIndex == 2 {
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(ConCopyTheme.Rows.selectedBorder, lineWidth: 1.5)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .id(2)

                        // All lists remain reachable by mouse and keyboard.
                        ForEach(Array(viewModel.lists.enumerated()), id: \.element.id) { index, list in
                            let digit = index + 3
                            Button(action: {
                                viewModel.assignMovingClipToList(at: index)
                            }) {
                                HStack(spacing: 8) {
                                    Image(systemName: "folder")
                                        .frame(width: 16)
                                    Text(list.name)
                                        .font(.system(size: 13, weight: clip.listId == list.id ? .semibold : .regular))
                                    Spacer()
                                    if index < 8 {
                                        PanelShortcutBadge(
                                            text: index == 7 ? "0" : "\(digit)",
                                            modifier: shortcutsManager.listModifierSymbol,
                                            isSelected: clip.listId == list.id
                                        )
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    clip.listId == list.id
                                        ? ConCopyTheme.Rows.selectedBackground
                                        : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                                .overlay {
                                    if highlightedIndex == digit {
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(ConCopyTheme.Rows.selectedBorder, lineWidth: 1.5)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .id(digit)
                        }
                    }
                }
                .frame(maxHeight: 340)
                .onChange(of: highlightedIndex) { _, index in
                    proxy.scrollTo(index)
                }
                .onChange(of: viewModel.lists.count) {
                    highlightedIndex = min(highlightedIndex, optionCount - 1)
                }
            }

            Divider().opacity(0.3)

            HStack {
                Spacer()
                Button("Cancel") {
                    viewModel.movingClip = nil
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard let window = event.window,
                      let panel = window.sheetParent as? FloatingPanel,
                      panel.viewModel === viewModel,
                      panel.attachedSheet === window else { return event }
                let keyMod = event.modifierFlags.intersection([.command, .option, .control, .shift])
                let expectedMod = shortcutsManager.listModifierFlags

                if event.keyCode == 53 { // ESC
                    viewModel.movingClip = nil
                    return nil
                }

                // Arrow keys: move keyboard highlight through options
                switch keyMod.isEmpty ? event.keyCode : UInt16.max {
                case 126: // Up
                    highlightedIndex = max(0, highlightedIndex - 1)
                    return nil
                case 125: // Down
                    highlightedIndex = min(optionCount - 1, highlightedIndex + 1)
                    return nil
                default:
                    break
                }

                // Return/Enter: activate highlighted option
                if keyMod.isEmpty && (event.keyCode == 36 || event.keyCode == 76) {
                    switch highlightedIndex {
                    case 0:
                        viewModel.assignMovingClipToAll()
                    case 1:
                        viewModel.assignMovingClip(toOptionIndex: 1)
                    case 2:
                        viewModel.convertMovingClipToSnippet()
                    default:
                        viewModel.assignMovingClipToList(at: highlightedIndex - 3)
                    }
                    return nil
                }

                if keyMod == expectedMod {
                    if let chars = event.charactersIgnoringModifiers?.lowercased(), chars == "a" {
                        viewModel.assignMovingClipToAll()
                        return nil
                    }

                    if let digit = GlobalShortcutsManager.digitIndex(forKeyCode: event.keyCode) {
                        viewModel.assignMovingClip(toOptionIndex: digit)
                        return nil
                    }
                }
                return event
            }
        }
        .onDisappear {
            if let monitor = eventMonitor {
                NSEvent.removeMonitor(monitor)
                eventMonitor = nil
            }
        }
    }
}
