import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    func applicationWillFinishLaunching(_ notification: Notification) {
        Prefs.register()
        OUIDatabase.shared.loadFromDisk()
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
        NSApp.mainMenu = buildMainMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Updater.shared.start()
    }

    @objc func openHelp(_ sender: Any?) {
        NSWorkspace.shared.open(URL(string: "https://github.com/andymerritt07/configpad/blob/main/GUIDE.md")!)
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }

    // MARK: netedit:// URLs (from BetterTerm)

    @objc func handleGetURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let c = URLComponents(string: s), c.scheme == "netedit" else { return }
        var q: [String: String] = [:]
        for item in c.queryItems ?? [] { q[item.name] = item.value ?? "" }

        func read(_ path: String?) -> String? {
            guard let path, let data = FileManager.default.contents(atPath: path) else { return nil }
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        }

        switch c.host {
        case "open":
            guard let path = q["file"], FileManager.default.fileExists(atPath: path) else { return }
            let url = URL(fileURLWithPath: path).standardizedFileURL
            if q["raw"] == "1" { Document.rawOpenPaths.insert(url.path) }
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
        case "new":
            var text: String?
            if let path = q["file"] {
                // Only read hand-off files BetterTerm wrote for us, then remove them.
                let file = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
                let allowed = NetTextView.handoffFolder.resolvingSymlinksInPath().standardizedFileURL.path + "/"
                if file.path.hasPrefix(allowed) {
                    text = read(file.path)
                    try? FileManager.default.removeItem(at: file)
                }
            }
            if let doc = try? NSDocumentController.shared.openUntitledDocumentAndDisplay(true) as? Document,
               let text, !text.isEmpty {
                doc.setText(text)
            }
        case "compare":
            guard let old = read(q["old"]), let new = read(q["new"]) else { return }
            Document.openComparison(old: old, oldName: q["oldName"] ?? "Old", new: new, newName: q["newName"] ?? "New")
        default:
            break
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: Tabs

    /// Enables the "+" button in the tab bar and Cmd-T.
    @objc func newWindowForTab(_ sender: Any?) {
        NSDocumentController.shared.newDocument(sender)
    }

    // MARK: Vendor database

    @objc func updateVendorDatabase(_ sender: Any?) {
        let db = OUIDatabase.shared
        let alert = NSAlert()
        alert.messageText = "Update MAC Vendor Database"
        var info = "ConfigPad will download the official IEEE OUI registries (MA-L, MA-M and MA-S, about 6 MB in total) "
            + "from standards-oui.ieee.org and keep a copy on this Mac for offline lookups."
        if let d = db.lastUpdated {
            info += "\n\nCurrent database: \(db.count.formatted()) vendors, updated "
                + d.formatted(date: .abbreviated, time: .shortened) + "."
        }
        alert.informativeText = info
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let progress = NSAlert()
        progress.messageText = "Downloading vendor database…"
        progress.informativeText = "This usually takes a few seconds."
        progress.addButton(withTitle: "Hide")
        let spinner = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 220, height: 20))
        spinner.style = .bar
        spinner.isIndeterminate = true
        spinner.startAnimation(nil)
        progress.accessoryView = spinner
        progress.window.makeKeyAndOrderFront(nil)

        db.update { result in
            progress.window.orderOut(nil)
            let done = NSAlert()
            switch result {
            case .success(let n):
                done.messageText = "Vendor database updated"
                done.informativeText = "\(n.formatted()) vendor prefixes loaded. Hover over any MAC address to see its vendor."
            case .failure(let e):
                done.alertStyle = .warning
                done.messageText = "Download failed"
                done.informativeText = e.localizedDescription
            }
            done.runModal()
        }
    }

    // MARK: Preference toggles

    @objc func toggleAutoConvert(_ sender: Any?) { Prefs.autoConvert.toggle() }
    @objc func toggleConvertOnOpen(_ sender: Any?) { Prefs.convertOnOpen.toggle() }
    @objc func toggleUppercaseMACs(_ sender: Any?) { Prefs.uppercaseMACs.toggle() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleAutoConvert(_:)): item.state = Prefs.autoConvert ? .on : .off
        case #selector(toggleConvertOnOpen(_:)): item.state = Prefs.convertOnOpen ? .on : .off
        case #selector(toggleUppercaseMACs(_:)): item.state = Prefs.uppercaseMACs ? .on : .off
        default: break
        }
        return true
    }

    // MARK: Menu

    private func item(_ title: String, _ action: String?, _ key: String = "",
                      _ mods: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action.map(NSSelectorFromString), keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        i.tag = tag
        return i
    }

    private func item(_ title: String, do action: Selector, _ key: String = "",
                      _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        return i
    }

    private func checkForUpdates() -> NSMenuItem {
        let i = NSMenuItem(title: "Check for Updates…", action: #selector(Updater.checkForUpdates(_:)), keyEquivalent: "")
        i.target = Updater.shared
        return i
    }

    private func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let m = NSMenu(title: title)
        items.forEach(m.addItem)
        let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        top.submenu = m
        return top
    }

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()
        let sep = { NSMenuItem.separator() }

        main.addItem(menu("ConfigPad", [
            item("About ConfigPad", "orderFrontStandardAboutPanel:"),
            checkForUpdates(),
            sep(),
            item("Hide ConfigPad", "hide:", "h"),
            item("Hide Others", "hideOtherApplications:", "h", [.command, .option]),
            item("Show All", "unhideAllApplications:"),
            sep(),
            item("Quit ConfigPad", "terminate:", "q"),
        ]))

        let recent = menu("Open Recent", [item("Clear Menu", "clearRecentDocuments:")])
        main.addItem(menu("File", [
            item("New", "newDocument:", "n"),
            item("New Tab", "newWindowForTab:", "t"),
            item("Open…", "openDocument:", "o"),
            recent,
            sep(),
            item("Close", "performClose:", "w"),
            item("Save…", "saveDocument:", "s"),
            item("Save As…", "saveDocumentAs:", "s", [.command, .shift]),
            item("Revert to Saved", "revertDocumentToSaved:"),
        ]))
        let setRecent = NSSelectorFromString("_setOpenRecentMenu:")
        if NSApp.responds(to: setRecent) { NSApp.perform(setRecent, with: recent.submenu) }

        let find = "performTextFinderAction:"
        main.addItem(menu("Edit", [
            item("Undo", "undo:", "z"),
            item("Redo", "redo:", "z", [.command, .shift]),
            sep(),
            item("Cut", "cut:", "x"),
            item("Copy", "copy:", "c"),
            item("Paste", "paste:", "v"),
            item("Delete", "delete:"),
            item("Select All", "selectAll:", "a"),
            sep(),
            menu("Find", [
                item("Find…", find, "f", tag: 1),
                item("Find and Replace…", find, "f", [.command, .option], tag: 12),
                item("Find Next", find, "g", tag: 2),
                item("Find Previous", find, "g", [.command, .shift], tag: 3),
                item("Use Selection for Find", find, "e", tag: 7),
                item("Jump to Selection", "centerSelectionInVisibleArea:", "j"),
            ]),
            item("Go to Line…", do: #selector(NetTextView.goToLine(_:)), "l"),
        ]))

        main.addItem(menu("Text", [
            item("Sort Lines", do: #selector(NetTextView.sortLinesAlphabetically(_:))),
            item("Sort Lines by IP Address", do: #selector(NetTextView.sortLinesByIP(_:))),
            item("Remove Duplicate Lines", do: #selector(NetTextView.removeDuplicateLines(_:))),
            sep(),
            item("Make Uppercase", "uppercaseWord:"),
            item("Make Lowercase", "lowercaseWord:"),
        ]))

        main.addItem(menu("Network", [
            item("Normalize MACs (xx:xx:xx:xx:xx:xx)", do: #selector(NetTextView.normalizeMACs(_:)), "m", [.command, .shift]),
            menu("Convert MACs To", [
                item("Cisco (xxxx.xxxx.xxxx)", do: #selector(NetTextView.convertMACsToCisco(_:))),
                item("Windows (XX-XX-XX-XX-XX-XX)", do: #selector(NetTextView.convertMACsToWindows(_:))),
                item("Bare (xxxxxxxxxxxx)", do: #selector(NetTextView.convertMACsToBare(_:))),
            ]),
            sep(),
            item("Extract MAC Addresses", do: #selector(NetTextView.extractMACAddresses(_:)), "m", [.command, .option]),
            item("Extract IP Addresses", do: #selector(NetTextView.extractIPAddresses(_:)), "i", [.command, .option]),
            item("Subnet Info…", do: #selector(NetTextView.showSubnetInfo(_:)), "i", [.command, .shift]),
            sep(),
            item("Look Up MAC Vendor…", do: #selector(NetTextView.lookUpMACVendor(_:)), "l", [.command, .shift]),
            item("Update MAC Vendor Database…", do: #selector(updateVendorDatabase(_:))),
            sep(),
            item("Compare Configs…", do: #selector(NetTextView.compareConfigs(_:)), "d", [.command, .option]),
            item("Send to BetterTerm…", do: #selector(NetTextView.sendToBetterTerm(_:)), "p", [.command, .option]),
            sep(),
            item("Auto-Convert MACs While Typing & Pasting", do: #selector(toggleAutoConvert(_:))),
            item("Convert MACs When Opening Files", do: #selector(toggleConvertOnOpen(_:))),
            item("Use Uppercase MACs", do: #selector(toggleUppercaseMACs(_:))),
        ]))

        main.addItem(menu("View", [
            item("Bigger", do: #selector(NetTextView.increaseEditorFont(_:)), "="),
            item("Smaller", do: #selector(NetTextView.decreaseEditorFont(_:)), "-"),
            item("Actual Size", do: #selector(NetTextView.resetEditorFont(_:)), "0"),
            sep(),
            item("Wrap Lines", do: #selector(NetTextView.toggleLineWrap(_:)), "w", [.command, .option]),
            sep(),
            item("Show Tab Bar", "toggleTabBar:"),
            item("Show All Tabs", "toggleTabOverview:", "\\", [.command, .shift]),
        ]))

        let window = menu("Window", [
            item("Minimize", "performMiniaturize:", "m"),
            item("Zoom", "performZoom:"),
            sep(),
            item("Show Previous Tab", "selectPreviousTab:", "\t", [.control, .shift]),
            item("Show Next Tab", "selectNextTab:", "\t", .control),
            item("Move Tab to New Window", "moveTabToNewWindow:"),
            item("Merge All Windows", "mergeAllWindows:"),
            sep(),
            item("Bring All to Front", "arrangeInFront:"),
        ])
        main.addItem(window)
        NSApp.windowsMenu = window.submenu

        let help = menu("Help", [item("ConfigPad Help", do: #selector(openHelp(_:)), "?")])
        main.addItem(help)
        NSApp.helpMenu = help.submenu

        return main
    }
}
