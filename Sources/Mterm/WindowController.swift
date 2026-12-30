import AppKit
import SwiftTerm

/// Time of the last output from a shell; written from SwiftTerm's I/O thread.
final class Activity: @unchecked Sendable {
    private let lock = NSLock()
    private var last: TimeInterval = 0

    func touch() {
        lock.lock()
        last = ProcessInfo.processInfo.systemUptime
        lock.unlock()
    }

    var idleTime: TimeInterval {
        lock.lock()
        defer { lock.unlock() }
        return ProcessInfo.processInfo.systemUptime - last
    }
}

@MainActor
final class Tab {
    let view: LocalProcessTerminalView
    let activity = Activity()
    /// Held here because the view only keeps a weak reference to its delegate.
    let clipboardGuard: ClipboardGuard
    /// Title set by the program through an escape sequence, if any.
    var explicitTitle: String?
    /// Output arrived while the tab was in the background.
    var unseen = false

    init(view: LocalProcessTerminalView) {
        self.view = view
        clipboardGuard = ClipboardGuard(view: view)
        view.terminalDelegate = clipboardGuard
    }

    /// Name of the foreground process on the tab's pty, e.g. "zsh" or "vim".
    var processName: String {
        let group = tcgetpgrp(view.process.childfd)
        var buffer = [CChar](repeating: 0, count: 256)
        guard group > 0, proc_name(group, &buffer, UInt32(buffer.count)) > 0 else { return "shell" }
        return String(cString: buffer)
    }

    var title: String {
        if let explicitTitle, !explicitTitle.isEmpty { return explicitTitle }
        return processName
    }
}

final class WindowController: NSObject, NSWindowDelegate, LocalProcessTerminalViewDelegate {
    let window: NSWindow
    var onClose: (WindowController) -> Void = { _ in }

    private let tabBar = TabBarView()
    private let host = NSView()
    private var tabs: [Tab] = []
    private var selected = 0
    private var timer: Timer?

    private static let working = NSColor(red: 0.98, green: 0.62, blue: 0.22, alpha: 1)
    private static let unseen = NSColor(red: 0.30, green: 0.48, blue: 0.98, alpha: 1)
    private static let idle = NSColor(red: 0.30, green: 0.85, blue: 0.40, alpha: 1)

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 640),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: Prefs.shared.theme.appearance)
        // See-through window: the tab bar and host paint the translucent background themselves.
        window.isOpaque = false
        window.backgroundColor = .clear
        // All colours here are sRGB. In a wide-gamut window, the default on a P3 display, macOS keeps the window's
        // buffers at 8 bytes per pixel; in an sRGB one it needs 4, which halves the app's largest use of memory.
        window.colorSpace = .sRGB
        host.wantsLayer = true
        host.layer?.backgroundColor = TabBarView.background.cgColor
        window.minSize = NSSize(width: 360, height: 200)
        window.delegate = self
        window.tabbingMode = .disallowed

        let content = window.contentView!
        let barHeight = max(window.frame.height - window.contentLayoutRect.height, 28)
        tabBar.onSelect = { [weak self] in self?.select($0) }
        tabBar.onClose = { [weak self] in self?.closeTab($0) }
        tabBar.onNew = { [weak self] in self?.newTab() }
        host.frame = NSRect(x: 0, y: 0, width: content.bounds.width, height: content.bounds.height - barHeight)
        host.autoresizingMask = [.width, .height]
        content.addSubview(host)
        attachTabBar(fullScreen: false)

        NotificationCenter.default.addObserver(self, selector: #selector(fontChanged),
                                               name: Prefs.changed, object: nil)
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTabBar() }
        }
        // Slack lets macOS batch this wakeup with others instead of waking just for it.
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        newTab()
        window.center()
    }

    // MARK: Tabs

    func newTab() {
        let view = TermView(frame: host.bounds.insetBy(dx: 4, dy: 2))
        view.autoresizingMask = [.width, .height]
        view.font = Prefs.shared.font
        Prefs.shared.theme.apply(to: view)
        view.processDelegate = self

        let tab = Tab(view: view)
        view.setProcessOutputHandler { [activity = tab.activity] in activity.touch() }
        tabs.append(tab)
        // The view needs its final size before the shell starts, so add it first.
        select(tabs.count - 1)

        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        var environment = Terminal.getEnvironmentVariables(termName: "xterm-256color")
        environment.append("TERM_PROGRAM=Mterm")
        // A leading dash in argv[0] makes it a login shell, so the user's profile is loaded.
        view.startProcess(executable: shell, environment: environment,
                          execName: "-" + (shell as NSString).lastPathComponent,
                          currentDirectory: Prefs.shared.resolvedStartDir)
    }

    func select(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        selected = index
        let tab = tabs[index]
        tab.unseen = false
        host.subviews.forEach { $0.removeFromSuperview() }
        tab.view.frame = host.bounds.insetBy(dx: 4, dy: 2)
        host.addSubview(tab.view)
        window.makeFirstResponder(tab.view)
        refreshTabBar()
    }

    func selectRelative(_ delta: Int) {
        guard !tabs.isEmpty else { return }
        select((selected + delta + tabs.count) % tabs.count)
    }

    func closeCurrentTab() { closeTab(selected) }

    func insertFiles() {
        if tabs.indices.contains(selected) { (tabs[selected].view as? TermView)?.insertFiles() }
    }

    func closeTab(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        let tab = tabs.remove(at: index)
        tab.view.processDelegate = nil
        tab.view.terminate()
        tab.view.removeFromSuperview()
        if tabs.isEmpty {
            window.close()
        } else {
            select(min(index > selected ? selected : max(selected - (index < selected ? 1 : 0), 0), tabs.count - 1))
        }
    }

    private func refreshTabBar() {
        tabBar.items = tabs.enumerated().map { index, tab in
            let busy = tab.activity.idleTime < 1
            if busy && index != selected { tab.unseen = true }
            let color = busy ? Self.working : (tab.unseen ? Self.unseen : Self.idle)
            return TabBarView.Item(title: tab.title, color: color)
        }
        tabBar.selected = selected
    }

    @objc private func fontChanged() {
        let font = Prefs.shared.font
        let theme = Prefs.shared.theme
        tabs.forEach {
            $0.view.font = font
            theme.apply(to: $0.view)
        }
        // The same notification carries theme and opacity changes.
        window.appearance = NSAppearance(named: theme.appearance)
        host.layer?.backgroundColor = TabBarView.background.cgColor
        tabBar.needsDisplay = true
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
        for tab in tabs {
            tab.view.processDelegate = nil
            tab.view.terminate()
        }
        tabs.removeAll()
        onClose(self)
    }

    /// The title bar swallows clicks aimed at content views beneath it, so the tab bar lives inside
    /// the title bar view. Full screen has no title bar; there it sits in the content view.
    private func attachTabBar(fullScreen: Bool) {
        let content = window.contentView!
        tabBar.removeFromSuperview()
        if !fullScreen, let titlebar = window.standardWindowButton(.closeButton)?.superview {
            tabBar.frame = titlebar.bounds
            tabBar.autoresizingMask = [.width, .height]
            titlebar.addSubview(tabBar, positioned: .below, relativeTo: nil)
        } else {
            let height = content.bounds.height - host.frame.height
            tabBar.frame = NSRect(x: 0, y: content.bounds.height - height, width: content.bounds.width, height: height)
            tabBar.autoresizingMask = [.width, .minYMargin]
            content.addSubview(tabBar)
        }
        tabBar.leftInset = fullScreen ? 0 : 78
        // The system traffic lights cannot be recoloured: hide them and let the tab bar draw themed ones.
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .compactMap { window.standardWindowButton($0) }
        buttons.forEach { $0.isHidden = true }
        tabBar.lightRects = fullScreen ? [] : buttons.map(\.frame)
    }

    func windowDidEnterFullScreen(_ notification: Notification) { attachTabBar(fullScreen: true) }
    func windowDidExitFullScreen(_ notification: Notification) { attachTabBar(fullScreen: false) }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        tabs.first { $0.view === source }?.explicitTitle = title
        refreshTabBar()
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        if let index = tabs.firstIndex(where: { $0.view === source }) { closeTab(index) }
    }
}
