import AppKit

/// Flat tab strip drawn in the title bar: centered title, status dot and ⌘N on the right.
final class TabBarView: NSView {
    struct Item: Equatable {
        var title: String
        var color: NSColor
    }

    var items: [Item] = [] { didSet { if items != oldValue { needsDisplay = true } } }
    var selected = 0 { didSet { if selected != oldValue { needsDisplay = true } } }
    /// Space kept free for the traffic lights (0 in full screen).
    var leftInset: CGFloat = 78 { didSet { needsDisplay = true } }
    var onSelect: (Int) -> Void = { _ in }
    var onClose: (Int) -> Void = { _ in }
    var onNew: () -> Void = {}
    /// Frames of the hidden system close, minimise and zoom buttons; theme-coloured discs are drawn there.
    var lightRects: [NSRect] = [] { didSet { needsDisplay = true } }

    private let plusWidth: CGFloat = 30
    private let maxTabWidth: CGFloat = 180
    /// Empty strip always kept before the + button so the window can be dragged.
    private let dragGap: CGFloat = 90
    private var hovered: Int?

    /// Translucent theme background shared by the tab bar and the terminal area.
    static var background: NSColor { Prefs.shared.theme.background.withAlphaComponent(Prefs.shared.opacity) }
    private var lineColor: NSColor { Prefs.shared.theme.line }
    private var dimText: NSColor { Prefs.shared.theme.dimText }

    override var mouseDownCanMoveWindow: Bool { false }

    private func tabRect(_ index: Int) -> NSRect {
        let room = max(bounds.width - leftInset - plusWidth - dragGap, 0)
        let width = min(maxTabWidth, room / CGFloat(max(items.count, 1)))
        return NSRect(x: leftInset + CGFloat(index) * width, y: 0, width: width, height: bounds.height)
    }

    private var plusRect: NSRect {
        NSRect(x: bounds.width - plusWidth, y: 0, width: plusWidth, height: bounds.height)
    }

    private func drawText(_ text: String, in rect: NSRect, color: NSColor, weight: NSFont.Weight,
                          size: CGFloat = 12, align: NSTextAlignment = .center) {
        let style = NSMutableParagraphStyle()
        style.alignment = align
        style.lineBreakMode = .byTruncatingTail
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let string = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: style,
        ])
        let height = ceil(font.ascender - font.descender)
        string.draw(in: NSRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height))
    }

    override func draw(_ dirtyRect: NSRect) {
        Self.background.setFill()
        bounds.fill(using: .copy)

        for (index, item) in items.enumerated() {
            let rect = tabRect(index)
            let active = index == selected
            lineColor.setFill()
            NSRect(x: rect.minX, y: 3, width: 1, height: rect.height - 6).fill()
            if index == items.count - 1 {
                NSRect(x: rect.maxX, y: 3, width: 1, height: rect.height - 6).fill()
            }

            var right = rect.maxX - 10
            if index < 9 {
                let shortcut = NSRect(x: right - 26, y: 0, width: 26, height: rect.height)
                drawText("⌘\(index + 1)", in: shortcut, color: active ? Prefs.shared.theme.text : dimText,
                         weight: .medium, size: 11, align: .right)
                right = shortcut.minX - 8
            }
            item.color.setFill()
            NSBezierPath(ovalIn: NSRect(x: right - 8, y: rect.midY - 4, width: 8, height: 8)).fill()

            if hovered == index {
                drawText("×", in: NSRect(x: rect.minX + 4, y: 1, width: 20, height: rect.height),
                         color: dimText, weight: .regular, size: 14)
            }
            let titleRect = NSRect(x: rect.minX + 26, y: 0, width: max(right - 14 - rect.minX - 26, 0), height: rect.height)
            drawText(item.title, in: titleRect, color: active ? Prefs.shared.theme.text : dimText,
                     weight: active ? .semibold : .medium)
        }

        // Grip dots marking the drag strip left of the + button.
        let grip = NSRect(x: plusRect.minX - dragGap, y: 0, width: dragGap, height: bounds.height)
        dimText.withAlphaComponent(0.6).setFill()
        for column in 0..<6 {
            for row in 0..<2 {
                let x = grip.midX - 17 + CGFloat(column) * 6
                let y = grip.midY - 4 + CGFloat(row) * 6
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 2, height: 2)).fill()
            }
        }

        lineColor.setFill()
        NSRect(x: plusRect.minX, y: 3, width: 1, height: bounds.height - 6).fill()
        drawText("+", in: plusRect.offsetBy(dx: 0, dy: 1), color: dimText, weight: .light, size: 16)

        for rect in lightRects {
            let disc = NSBezierPath(ovalIn: lightDisc(rect).insetBy(dx: 0.5, dy: 0.5))
            Prefs.shared.theme.lightFill.setFill()
            disc.fill()
            lineColor.setStroke()
            disc.stroke()
        }
    }

    private func lightDisc(_ rect: NSRect) -> NSRect {
        NSRect(x: rect.midX - 5, y: rect.midY - 5, width: 10, height: 10)
    }

    private func tabIndex(at point: NSPoint) -> Int? {
        items.indices.first { tabRect($0).contains(point) }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let light = lightRects.firstIndex(where: { lightDisc($0).insetBy(dx: -2, dy: -2).contains(point) }) {
            switch light {
            case 0: window?.performClose(nil)
            case 1: window?.miniaturize(nil)
            default: window?.toggleFullScreen(nil)
            }
        } else if plusRect.contains(point) {
            onNew()
        } else if let index = tabIndex(at: point) {
            if point.x < tabRect(index).minX + 24 { onClose(index) } else { onSelect(index) }
        } else if event.clickCount == 2 {
            window?.zoom(nil)
        } else {
            window?.performDrag(with: event)
        }
    }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
        super.updateTrackingAreas()
    }

    private func setHovered(_ index: Int?) {
        if hovered != index {
            hovered = index
            needsDisplay = true
        }
    }

    override func mouseMoved(with event: NSEvent) { setHovered(tabIndex(at: convert(event.locationInWindow, from: nil))) }
    override func mouseExited(with event: NSEvent) { setHovered(nil) }
}
