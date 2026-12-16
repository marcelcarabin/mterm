import AppKit
import SwiftTerm

/// Colours for the terminal area and the tab bar. The window background is `background` at the
/// opacity chosen in Settings.
struct Theme {
    let name: String
    let appearance: NSAppearance.Name
    let background: NSColor
    let foreground: NSColor
    let caret: NSColor
    let selection: NSColor
    /// The 16 ANSI colours: black, red, green, yellow, blue, magenta, cyan, white, then the bright set.
    let ansi: [SwiftTerm.Color]
    /// Tab separators and the outline of the drawn traffic lights.
    let line: NSColor
    /// Text of the selected tab.
    let text: NSColor
    /// Text of the other tabs, shortcuts, + and the drag grip.
    let dimText: NSColor
    /// Fill of the drawn traffic lights.
    let lightFill: NSColor
    /// Least WCAG contrast ratio between text and the cell behind it; SwiftTerm lightens or darkens
    /// text that falls short (1 = off). Keeps dim text and dark-theme app colours readable.
    var minimumContrast: CGFloat = 1

    static let all = [dark, xcodeLight]
    static let defaultName = dark.name

    static func named(_ name: String) -> Theme { all.first { $0.name == name } ?? dark }

    /// The original Mterm look: translucent black with SwiftTerm's Terminal.app palette.
    static let dark = Theme(
        name: "Dark",
        appearance: .darkAqua,
        background: .black,
        foreground: NSColor(white: 0.87, alpha: 1),
        caret: .selectedControlColor,
        selection: NSColor(srgbRed: 0x2A / 255, green: 0x5B / 255, blue: 0xC4 / 255, alpha: 1),
        ansi: terminalAppColorsBlueCyan,
        line: NSColor(white: 0.32, alpha: 1),
        text: .white,
        dimText: NSColor(white: 0.55, alpha: 1),
        lightFill: .black)

    /// Xcode's "Default (Light)" editor theme: white background, near-black text, and the editor's
    /// syntax colours (keyword purple, string red, number blue, comment grey) as the ANSI palette.
    /// "White" and "bright white" are dark greys so programs that print white text stay readable.
    static let xcodeLight = Theme(
        name: "Xcode Light",
        appearance: .aqua,
        background: .white,
        foreground: rgb(0x262626),
        caret: rgb(0x000000),
        selection: rgb(0xA4CDFF),
        ansi: [
            0x262626, 0xC41A16, 0x248A3D, 0x78492A, 0x0F68A0, 0x9B2393, 0x326D74, 0x6C7986,
            0x5D6C79, 0xD12F1B, 0x3D9A52, 0x9A6A2E, 0x1C00CF, 0xAD3DA4, 0x3E8087, 0x3C3C43,
        ].map(ansi),
        line: NSColor(white: 0.80, alpha: 1),
        text: .black,
        dimText: NSColor(white: 0.45, alpha: 1),
        lightFill: NSColor(white: 0.92, alpha: 1),
        minimumContrast: 4.5)

    /// Terminal.app palette, but ANSI cyan (6) and bright cyan (14) replaced with the Mterm blue.
    /// Claude Code's TUI paints selected tabs and highlights in cyan; this turns that turquoise blue.
    private static let terminalAppColorsBlueCyan: [SwiftTerm.Color] = {
        var c = SwiftTerm.Color.terminalAppColors
        c[6] = ansi(0x2A5BC4)   // cyan
        c[14] = ansi(0x4A82E6)  // bright cyan
        return c
    }()

    private static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func ansi(_ hex: Int) -> SwiftTerm.Color {
        SwiftTerm.Color(red8: UInt16(hex >> 16 & 0xFF), green8: UInt16(hex >> 8 & 0xFF), blue8: UInt16(hex & 0xFF))
    }

    /// Applies the terminal colours to one tab's view.
    func apply(to view: LocalProcessTerminalView) {
        // Fully transparent (the window paints the background), but in the theme's colour: SwiftTerm
        // mixes dim text toward it, draws reverse video with it and measures contrast against it.
        view.nativeBackgroundColor = background.withAlphaComponent(0)
        view.minimumContrastRatio = minimumContrast
        view.nativeForegroundColor = foreground
        view.caretColor = caret
        view.selectedTextBackgroundColor = selection
        view.installColors(ansi)
    }
}
