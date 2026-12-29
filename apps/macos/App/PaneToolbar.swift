// apps/macos/App/PaneToolbar.swift (envsurance)
import AppKit

/// The row along the top of Envsurance's window with an icon and a name for each pane, the open one marked. It is
/// macOS's own toolbar in the style of a settings window, which SwiftUI offers for its `Settings` scene only.
final class PaneToolbar: NSObject, NSToolbarDelegate {
    private let toolbar = NSToolbar(identifier: "Panes")
    /// Opens the pane the user clicked.
    private let open: (MainPane) -> Void

    init(open: @escaping (MainPane) -> Void) {
        self.open = open
        super.init()
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
    }

    /// Puts the row on `window`.
    func attach(to window: NSWindow) {
        window.toolbarStyle = .preference
        window.toolbar = toolbar
    }

    /// Marks `pane` as the open one.
    func mark(_ pane: MainPane) {
        toolbar.selectedItemIdentifier = NSToolbarItem.Identifier(pane.rawValue)
    }

    @objc private func choose(_ item: NSToolbarItem) {
        if let pane = MainPane(rawValue: item.itemIdentifier.rawValue) {
            open(pane)
        }
    }

    // MARK: What macOS asks

    private var identifiers: [NSToolbarItem.Identifier] {
        MainPane.allCases.map { NSToolbarItem.Identifier($0.rawValue) }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        identifiers
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        identifiers
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        identifiers
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let pane = MainPane(rawValue: itemIdentifier.rawValue) else {
            return nil
        }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = String(localized: pane.title)
        item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: nil)
        // The whole item is the button, icon and name, as in a settings window.
        item.isBordered = false
        item.target = self
        item.action = #selector(choose(_:))
        return item
    }
}
