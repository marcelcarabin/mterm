import AppKit
import SwiftTerm

/// Sits between a terminal view and its built-in delegate and refuses clipboard access requested by
/// program output (OSC 52 and the Kitty clipboard protocol). Without it anything printed in a tab,
/// such as a remote host over ssh or the contents of a file, could read or replace the clipboard.
/// Copy and paste done by the user (⌘C, ⌘V) do not pass through here.
@MainActor
final class ClipboardGuard: TerminalViewDelegate {
    private weak var view: LocalProcessTerminalView?

    init(view: LocalProcessTerminalView) { self.view = view }

    // MARK: Refused

    func clipboardCopy(source: TerminalView, content: Data) {}
    func clipboardRead(source: TerminalView) -> Data? { nil }
    func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities { [] }

    func kittyClipboardAvailableMimeTypes(source: TerminalView, location: KittyClipboardLocation) -> [String]? { nil }

    func kittyClipboardRead(source: TerminalView, location: KittyClipboardLocation,
                            mimeType: String) -> KittyClipboardReadResult? { nil }

    func kittyClipboardWrite(source: TerminalView, location: KittyClipboardLocation,
                             content: KittyClipboardWriteContent) -> KittyClipboardWriteResult { .unsupported }

    func kittyClipboardRequestPermission(source: TerminalView,
                                         request: KittyClipboardPermissionRequest) -> KittyClipboardPermissionResult { .deny }

    // MARK: Forwarded unchanged

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        view?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }

    func setTerminalTitle(source: TerminalView, title: String) { view?.setTerminalTitle(source: source, title: title) }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        view?.hostCurrentDirectoryUpdate(source: source, directory: directory)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) { view?.send(source: source, data: data) }
    func scrolled(source: TerminalView, position: Double) { view?.scrolled(source: source, position: position) }
    func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) { view?.requestOpenLink(source: source, request: request) }
    func bell(source: TerminalView) { view?.bell(source: source) }
    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) { view?.iTermContent(source: source, content: content) }
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) { view?.rangeChanged(source: source, startY: startY, endY: endY) }

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        view?.programStatusChanged(source: source, records: records)
    }
}
