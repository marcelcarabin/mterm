import AppKit
import SwiftTerm

/// Terminal view that pastes copied files, and accepts dropped ones, as their full paths.
///
/// For a file copied in Finder the pasteboard's plain string is only the file name, which is what
/// SwiftTerm would paste. Programs need the path: a shell to use it as an argument, Claude Code to
/// attach a pasted screenshot.
final class TermView: LocalProcessTerminalView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .string])
        setCursorStyle(.steadyBlock)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL, .string])
        setCursorStyle(.steadyBlock)
    }

    /// The cursor never blinks. SwiftTerm blinks it with a repeating Core Animation fade, which
    /// makes the window server recomposite the translucent window at the display's refresh rate
    /// for as long as the terminal has focus: a steady drain on the battery. Programs that ask
    /// for a blinking shape get the same shape, steady.
    nonisolated override func cursorStyleChanged(source: Terminal, newStyle: CursorStyle) {
        let steady: CursorStyle
        switch newStyle {
        case .blinkBlock: steady = .steadyBlock
        case .blinkBar: steady = .steadyBar
        case .blinkUnderline: steady = .steadyUnderline
        default: steady = newStyle
        }
        // Storing the steady shape calls back here with it, which passes it on to the view.
        if steady != newStyle { source.setCursorStyle(steady) } else { super.cursorStyleChanged(source: source, newStyle: newStyle) }
    }

    override func paste(_ sender: Any) {
        if !pasteFiles(from: .general) { super.paste(sender) }
    }

    /// Pastes the paths of the files on `pasteboard`; false when it holds none.
    private func pasteFiles(from pasteboard: NSPasteboard) -> Bool {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                          options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else { return false }
        pastePaths(of: urls)
        return true
    }

    private func pastePaths(of urls: [URL]) {
        pasteText(urls.map { Self.shellEscaped($0.path) }.joined(separator: " "))
    }

    /// ⌘I: a file browser opening on the Desktop; the chosen files are pasted as their paths.
    func insertFiles() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.prompt = "Insert"
        panel.message = "Choose files to insert as paths"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, !panel.urls.isEmpty else { return }
            self.pastePaths(of: panel.urls)
            self.window?.makeFirstResponder(self)
        }
    }

    // MARK: Drag and drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        if !pasteFiles(from: pasteboard) {
            guard let text = pasteboard.string(forType: .string), !text.isEmpty else { return false }
            pasteText(text)
        }
        window?.makeFirstResponder(self)
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    /// Backslash-escapes everything a shell would treat specially, as Terminal and iTerm do.
    static func shellEscaped(_ path: String) -> String {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-+,:@%=~"))
        var result = ""
        for scalar in path.unicodeScalars {
            if scalar.isASCII && !safe.contains(scalar) { result.append("\\") }
            result.unicodeScalars.append(scalar)
        }
        return result
    }
}
