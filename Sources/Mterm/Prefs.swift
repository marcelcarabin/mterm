import AppKit

/// Font, theme, opacity and start directory settings: the only persisted state in the app.
final class Prefs {
    static let shared = Prefs()
    static let changed = Notification.Name("MtermFontChanged")
    static let defaultName = "FiraCode-Retina"
    static let defaultSize: CGFloat = 17
    static let defaultOpacity: CGFloat = 0.8
    static let defaultStartDir = "~/dc/CommerceMDS/dcstore"

    private let defaults = UserDefaults.standard

    var fontName: String { defaults.string(forKey: "fontName") ?? Prefs.defaultName }

    var fontSize: CGFloat {
        let size = defaults.double(forKey: "fontSize")
        return size > 0 ? CGFloat(size) : Prefs.defaultSize
    }

    var font: NSFont {
        NSFont(name: fontName, size: fontSize)
            ?? NSFont(name: "FiraCode-Regular", size: fontSize)
            ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    var theme: Theme { Theme.named(defaults.string(forKey: "theme") ?? Theme.defaultName) }

    /// Opacity of the theme's window background: 0.2 (see-through) to 1 (solid).
    var opacity: CGFloat {
        guard defaults.object(forKey: "opacity") != nil else { return Prefs.defaultOpacity }
        return CGFloat(min(max(defaults.double(forKey: "opacity"), 0.2), 1))
    }

    /// Directory new tabs open in, as typed (may start with ~).
    var startDir: String { defaults.string(forKey: "startDir") ?? Prefs.defaultStartDir }

    /// Expanded start directory, or home when it is empty or not a directory.
    var resolvedStartDir: String {
        let path = (startDir as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        guard !path.isEmpty, FileManager.default.fileExists(atPath: path, isDirectory: &isDir),
              isDir.boolValue else { return NSHomeDirectory() }
        return path
    }

    func set(startDir: String) {
        defaults.set(startDir.trimmingCharacters(in: .whitespaces), forKey: "startDir")
    }

    func set(name: String? = nil, size: CGFloat? = nil, opacity: CGFloat? = nil, theme: String? = nil) {
        if let theme { defaults.set(theme, forKey: "theme") }
        if let opacity { defaults.set(Double(min(max(opacity, 0.2), 1)), forKey: "opacity") }
        if let name { defaults.set(name, forKey: "fontName") }
        if let size { defaults.set(Double(min(max(size, 6), 72)), forKey: "fontSize") }
        NotificationCenter.default.post(name: Prefs.changed, object: nil)
    }
}

final class SettingsController: NSObject, NSTextFieldDelegate {
    private var window: NSWindow?
    private let familyPopup = NSPopUpButton()
    private let stylePopup = NSPopUpButton()
    private let sizeField = NSTextField()
    private let stepper = NSStepper()
    private let themePopup = NSPopUpButton()
    private let opacitySlider = NSSlider()
    private let opacityLabel = NSTextField(labelWithString: "")
    private let dirField = NSTextField()
    /// PostScript names matching the entries of stylePopup.
    private var styleNames: [String] = []

    func show() {
        if window == nil { build() }
        refresh()
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let families = Set(NSFontManager.shared.availableFontNames(with: .fixedPitchFontMask)?
            .compactMap { NSFont(name: $0, size: 12)?.familyName } ?? []).sorted()
        familyPopup.addItems(withTitles: families)
        familyPopup.target = self
        familyPopup.action = #selector(familyChanged)
        stylePopup.target = self
        stylePopup.action = #selector(styleChanged)

        sizeField.alignment = .right
        sizeField.delegate = self
        sizeField.target = self
        sizeField.action = #selector(sizeTyped)
        sizeField.widthAnchor.constraint(equalToConstant: 48).isActive = true
        stepper.minValue = 6
        stepper.maxValue = 72
        stepper.increment = 1
        stepper.valueWraps = false
        stepper.target = self
        stepper.action = #selector(sizeStepped)

        themePopup.addItems(withTitles: Theme.all.map(\.name))
        themePopup.target = self
        themePopup.action = #selector(themeChanged)

        let sizeRow = NSStackView(views: [sizeField, stepper])
        sizeRow.spacing = 4

        opacitySlider.minValue = 20
        opacitySlider.maxValue = 100
        opacitySlider.isContinuous = true
        opacitySlider.target = self
        opacitySlider.action = #selector(opacityChanged)
        opacityLabel.alignment = .right
        opacityLabel.widthAnchor.constraint(equalToConstant: 40).isActive = true
        let opacityRow = NSStackView(views: [opacitySlider, opacityLabel])
        opacityRow.spacing = 6
        dirField.placeholderString = "~ (home)"
        dirField.delegate = self
        dirField.target = self
        dirField.action = #selector(dirTyped)
        let chooseButton = NSButton(title: "Choose…", target: self, action: #selector(chooseDir))
        let dirRow = NSStackView(views: [dirField, chooseButton])
        dirRow.spacing = 6
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Font:"), familyPopup],
            [NSTextField(labelWithString: "Style:"), stylePopup],
            [NSTextField(labelWithString: "Size:"), sizeRow],
            [NSTextField(labelWithString: "Theme:"), themePopup],
            [NSTextField(labelWithString: "Opacity:"), opacityRow],
            [NSTextField(labelWithString: "Start in:"), dirRow],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 10
        grid.translatesAutoresizingMaskIntoConstraints = false

        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 256),
                           styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.title = "Settings"
        win.isReleasedWhenClosed = false
        let content = win.contentView!
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            familyPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
        ])
        win.center()
        window = win
    }

    /// Syncs the controls with the stored settings.
    func refresh() {
        guard window != nil else { return }
        let font = Prefs.shared.font
        if let family = font.familyName { familyPopup.selectItem(withTitle: family) }
        loadStyles(select: font.fontName)
        sizeField.stringValue = String(format: "%g", Prefs.shared.fontSize)
        stepper.doubleValue = Double(Prefs.shared.fontSize)
        themePopup.selectItem(withTitle: Prefs.shared.theme.name)
        let percent = (Double(Prefs.shared.opacity) * 100).rounded()
        opacitySlider.doubleValue = percent
        opacityLabel.stringValue = "\(Int(percent))%"
        dirField.stringValue = Prefs.shared.startDir
    }

    private func loadStyles(select psName: String?) {
        let members = NSFontManager.shared.availableMembers(ofFontFamily: familyPopup.titleOfSelectedItem ?? "") ?? []
        styleNames = members.compactMap { $0.first as? String }
        stylePopup.removeAllItems()
        stylePopup.addItems(withTitles: members.map { ($0.count > 1 ? $0[1] as? String : nil) ?? "Regular" })
        if let psName, let index = styleNames.firstIndex(of: psName) {
            stylePopup.selectItem(at: index)
        } else if let index = members.firstIndex(where: { ($0.count > 1 ? $0[1] as? String : nil) == "Regular" }) {
            stylePopup.selectItem(at: index)
        }
    }

    @objc private func familyChanged() {
        loadStyles(select: nil)
        styleChanged()
    }

    @objc private func styleChanged() {
        let index = stylePopup.indexOfSelectedItem
        guard styleNames.indices.contains(index) else { return }
        Prefs.shared.set(name: styleNames[index])
    }

    @objc private func sizeTyped() {
        guard let size = Double(sizeField.stringValue), size > 0 else { return refresh() }
        Prefs.shared.set(size: CGFloat(size))
        refresh()
    }

    @objc private func sizeStepped() {
        Prefs.shared.set(size: CGFloat(stepper.doubleValue))
        refresh()
    }

    @objc private func themeChanged() {
        if let name = themePopup.titleOfSelectedItem { Prefs.shared.set(theme: name) }
    }

    @objc private func opacityChanged() {
        Prefs.shared.set(opacity: CGFloat(opacitySlider.doubleValue.rounded() / 100))
        opacityLabel.stringValue = "\(Int(opacitySlider.doubleValue.rounded()))%"
    }

    @objc private func dirTyped() { Prefs.shared.set(startDir: dirField.stringValue) }

    @objc private func chooseDir() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.directoryURL = URL(fileURLWithPath: Prefs.shared.resolvedStartDir)
        guard let window, panel.runModal() == .OK, let url = panel.url else { return }
        let home = NSHomeDirectory()
        var path = url.path
        if path == home || path.hasPrefix(home + "/") { path = "~" + path.dropFirst(home.count) }
        Prefs.shared.set(startDir: path)
        refresh()
        window.makeKeyAndOrderFront(nil)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        if (obj.object as? NSTextField) === dirField { dirTyped() } else { sizeTyped() }
    }
}
