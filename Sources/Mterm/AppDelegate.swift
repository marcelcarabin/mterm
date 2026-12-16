import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controllers: [WindowController] = []
    private let settings = SettingsController()

    private var current: WindowController? {
        controllers.first { $0.window === NSApp.keyWindow } ?? controllers.first { $0.window === NSApp.mainWindow }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        newWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // MARK: Actions

    @objc func newWindow(_ sender: Any?) {
        let controller = WindowController()
        controller.onClose = { [weak self] closed in self?.controllers.removeAll { $0 === closed } }
        controllers.append(controller)
        if let key = NSApp.keyWindow, key !== controller.window {
            controller.window.setFrameTopLeftPoint(controller.window.cascadeTopLeft(from:
                NSPoint(x: key.frame.minX, y: key.frame.maxY)))
        }
        controller.window.makeKeyAndOrderFront(nil)
    }

    @objc func newTab(_ sender: Any?) {
        if let current { current.newTab() } else { newWindow(nil) }
    }

    /// ⌘W closes a tab in a terminal window and the window itself anywhere else (Settings).
    @objc func closeTab(_ sender: Any?) {
        if let key = NSApp.keyWindow, !controllers.contains(where: { $0.window === key }) {
            key.performClose(nil)
        } else {
            current?.closeCurrentTab()
        }
    }

    @objc func selectTab(_ sender: NSMenuItem) { current?.select(sender.tag) }
    @objc func nextTab(_ sender: Any?) { current?.selectRelative(1) }
    @objc func previousTab(_ sender: Any?) { current?.selectRelative(-1) }
    @objc func showSettings(_ sender: Any?) { settings.show() }
    @objc func insertFiles(_ sender: Any?) { current?.insertFiles() }

    @objc func biggerFont(_ sender: Any?) { resize(to: Prefs.shared.fontSize + 1) }
    @objc func smallerFont(_ sender: Any?) { resize(to: Prefs.shared.fontSize - 1) }
    @objc func resetFont(_ sender: Any?) { resize(to: Prefs.defaultSize) }

    private func resize(to size: CGFloat) {
        Prefs.shared.set(size: size)
        settings.refresh()
    }

    // MARK: Menu

    private func buildMenu() {
        let main = NSMenu()

        func menu(_ title: String, _ build: (NSMenu) -> Void) {
            let item = NSMenuItem()
            let submenu = NSMenu(title: title)
            build(submenu)
            item.submenu = submenu
            main.addItem(item)
        }

        @discardableResult
        func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String,
                 _ modifiers: NSEvent.ModifierFlags = .command, target: Bool = true) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            if target { item.target = self }
            return item
        }

        menu("Mterm") { m in
            add(m, "About Mterm", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), "", target: false)
            m.addItem(.separator())
            add(m, "Settings…", #selector(showSettings), ",")
            m.addItem(.separator())
            add(m, "Hide Mterm", #selector(NSApplication.hide(_:)), "h", target: false)
            add(m, "Quit Mterm", #selector(NSApplication.terminate(_:)), "q", target: false)
        }
        menu("Shell") { m in
            add(m, "New Window", #selector(newWindow), "n")
            add(m, "New Tab", #selector(newTab), "t")
            m.addItem(.separator())
            add(m, "Insert File Path…", #selector(insertFiles), "i")
            m.addItem(.separator())
            add(m, "Close Tab", #selector(closeTab), "w")
        }
        menu("Edit") { m in
            add(m, "Copy", #selector(NSText.copy(_:)), "c", target: false)
            add(m, "Paste", #selector(NSText.paste(_:)), "v", target: false)
            add(m, "Select All", #selector(NSText.selectAll(_:)), "a", target: false)
        }
        menu("View") { m in
            add(m, "Bigger Font", #selector(biggerFont), "+")
            add(m, "Bigger Font", #selector(biggerFont), "=").isHidden = true
            add(m, "Smaller Font", #selector(smallerFont), "-")
            add(m, "Default Font Size", #selector(resetFont), "0")
            m.addItem(.separator())
            add(m, "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control], target: false)
        }
        menu("Window") { m in
            add(m, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m", target: false)
            m.addItem(.separator())
            add(m, "Next Tab", #selector(nextTab), "]", [.command, .shift])
            add(m, "Previous Tab", #selector(previousTab), "[", [.command, .shift])
            m.addItem(.separator())
            for index in 0..<9 {
                add(m, "Tab \(index + 1)", #selector(selectTab), "\(index + 1)").tag = index
            }
            NSApp.windowsMenu = m
        }
        NSApp.mainMenu = main
    }
}
