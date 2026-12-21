import Cocoa
import Carbon
import CoreGraphics
import ServiceManagement

// MARK: - 输入法管理

class InputSourceManager {
    static func currentSourceID() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let idRef = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return nil
        }
        return Unmanaged<AnyObject>.fromOpaque(idRef).takeUnretainedValue() as? String
    }

    static func currentSourceName() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let nameRef = TISGetInputSourceProperty(source, kTISPropertyLocalizedName) else {
            return nil
        }
        return Unmanaged<AnyObject>.fromOpaque(nameRef).takeUnretainedValue() as? String
    }

    static func isChineseInputSource(_ sourceID: String) -> Bool {
        let chinesePatterns = [
            "com.apple.inputmethod.SCIM",
            "com.apple.inputmethod.TCIM",
            "com.apple.inputmethod.ironwood",
            "com.sogou.inputmethod",
            "com.baidu.inputmethod",
            "com.bytedance.inputmethod",
            "com.tencent.inputmethod",
            "com.iflytek.inputmethod",
            "im.rime.inputmethod",
        ]
        return chinesePatterns.contains(where: { sourceID.hasPrefix($0) })
    }
}

// MARK: - 个性化设置

final class AppSettings {
    static let shared = AppSettings()

    static let defaultChineseColor = NSColor(red: 255/255, green: 69/255, blue: 58/255, alpha: 0.9)
    static let defaultEnglishColor = NSColor(red: 50/255, green: 215/255, blue: 75/255, alpha: 0.9)

    enum IndicatorMode: String {
        case color
        case text
    }

    private enum Keys {
        static let hideWhileTyping = "indicator.hideWhileTyping"
        static let indicatorMode = "indicator.mode"
        static let indicatorSize = "indicator.size"
        static let chineseColor = "indicator.chineseColor"
        static let englishColor = "indicator.englishColor"
    }

    private let defaults = UserDefaults.standard

    private init() {}

    var hideWhileTyping: Bool {
        get { defaults.object(forKey: Keys.hideWhileTyping) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.hideWhileTyping) }
    }

    var indicatorMode: IndicatorMode {
        get {
            guard let rawValue = defaults.string(forKey: Keys.indicatorMode) else { return .color }
            return IndicatorMode(rawValue: rawValue) ?? .color
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.indicatorMode) }
    }

    var indicatorSize: CGFloat {
        get {
            let value = defaults.object(forKey: Keys.indicatorSize) as? Double ?? 10
            return CGFloat(min(max(value, 8), 40))
        }
        set {
            defaults.set(Double(min(max(newValue, 8), 40)), forKey: Keys.indicatorSize)
        }
    }

    var chineseColor: NSColor {
        get { color(forKey: Keys.chineseColor) ?? Self.defaultChineseColor }
        set { setColor(newValue, forKey: Keys.chineseColor) }
    }

    var englishColor: NSColor {
        get { color(forKey: Keys.englishColor) ?? Self.defaultEnglishColor }
        set { setColor(newValue, forKey: Keys.englishColor) }
    }

    func resetIndicatorSettings() {
        hideWhileTyping = true
        indicatorMode = .color
        indicatorSize = 10
        chineseColor = Self.defaultChineseColor
        englishColor = Self.defaultEnglishColor
    }

    private func color(forKey key: String) -> NSColor? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data)
    }

    private func setColor(_ color: NSColor, forKey key: String) {
        guard let data = try? NSKeyedArchiver.archivedData(
            withRootObject: color,
            requiringSecureCoding: true
        ) else { return }
        defaults.set(data, forKey: key)
    }
}

// MARK: - 浮动指示器

class CursorIndicatorManager {
    private var indicatorWindow: NSWindow?
    private var trackingTimer: Timer?
    private var isChinese = false

    static let shared = CursorIndicatorManager()

    func start() {
        if indicatorWindow == nil { createIndicatorWindow() }
        if trackingTimer == nil { startTracking() }
        refreshView()
    }

    func stop() {
        trackingTimer?.invalidate()
        trackingTimer = nil
        indicatorWindow?.orderOut(nil)
        indicatorWindow = nil
    }

    func updateColor(isChinese: Bool) {
        self.isChinese = isChinese
        refreshView()
    }

    func applySettings() {
        guard let window = indicatorWindow else { return }
        let size = contentSizeForCurrentMode()
        if window.contentView?.frame.size != size {
            window.setContentSize(size)
            window.contentView?.frame = NSRect(origin: .zero, size: size)
        }
        refreshView()
    }

    private func contentSizeForCurrentMode() -> NSSize {
        let size = AppSettings.shared.indicatorSize
        switch AppSettings.shared.indicatorMode {
        case .color:
            return NSSize(width: size, height: size)
        case .text:
            return NSSize(width: max(30, size * 2.8), height: max(20, size * 1.8))
        }
    }

    private func refreshView() {
        guard let contentView = indicatorWindow?.contentView as? IndicatorView else { return }
        contentView.isChinese = isChinese
        contentView.indicatorColor = isChinese
            ? AppSettings.shared.chineseColor
            : AppSettings.shared.englishColor
        contentView.needsDisplay = true
    }

    private func createIndicatorWindow() {
        let size = contentSizeForCurrentMode()
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]

        let view = IndicatorView(frame: NSRect(origin: .zero, size: size))
        window.contentView = view
        indicatorWindow = window
    }

    private func startTracking() {
        trackingTimer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { [weak self] _ in
            guard let self = self, let window = self.indicatorWindow else { return }

            let lastKeyDown = CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: .keyDown
            )
            let lastMouseMoved = CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: .mouseMoved
            )
            let shouldHide = AppSettings.shared.hideWhileTyping && lastKeyDown < lastMouseMoved

            if shouldHide {
                if window.isVisible { window.orderOut(nil) }
                return
            }

            let loc = NSEvent.mouseLocation
            let isTextMode = AppSettings.shared.indicatorMode == .text
            window.setFrameOrigin(NSPoint(
                x: loc.x + (isTextMode ? 6 : 12),
                y: loc.y - window.frame.height - (isTextMode ? 2 : 8)
            ))
            if !window.isVisible { window.orderFront(nil) }
        }
    }
}

class IndicatorView: NSView {
    var isChinese = false {
        didSet { needsDisplay = true }
    }

    var indicatorColor: NSColor = AppSettings.defaultEnglishColor {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        switch AppSettings.shared.indicatorMode {
        case .color:
            drawColorIndicator()
        case .text:
            drawTextIndicator()
        }
    }

    private func drawColorIndicator() {
        let inset = max(0.8, bounds.width * 0.08)
        let path = NSBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset))
        indicatorColor.setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.8).setStroke()
        path.lineWidth = max(0.8, bounds.width * 0.065)
        path.stroke()
    }

    private func drawTextIndicator() {
        let text = (isChinese ? "中" : "EN") as NSString
        let fontSize = max(10, AppSettings.shared.indicatorSize * 1.2)
        let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        let baseAttributes: [NSAttributedString.Key: Any] = [.font: font]

        // 先画较粗的白色轮廓，再覆盖黑色文字，效果与系统鼠标指针一致。
        let outlineAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .strokeColor: NSColor.white,
            .strokeWidth: -8.0,
        ]
        let textSize = text.size(withAttributes: baseAttributes)
        let origin = NSPoint(
            x: (bounds.width - textSize.width) / 2,
            y: (bounds.height - textSize.height) / 2
        )
        text.draw(at: origin, withAttributes: outlineAttributes)

        let fillAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black,
        ]
        text.draw(at: origin, withAttributes: fillAttributes)
    }
}

// MARK: - 菜单栏图标

enum MenuBarIconRenderer {
    static func make(isChinese: Bool) -> NSImage {
        let configuredColor = AppSettings.shared.indicatorMode == .text
            ? NSColor.black
            : (isChinese ? AppSettings.shared.chineseColor : AppSettings.shared.englishColor)
        let color = configuredColor.withAlphaComponent(1.0)

        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { _ in
            let arrow = NSBezierPath()
            arrow.move(to: NSPoint(x: 4.0, y: 18.0))
            arrow.line(to: NSPoint(x: 4.0, y: 3.0))
            arrow.line(to: NSPoint(x: 7.6, y: 7.6))
            arrow.line(to: NSPoint(x: 10.2, y: 3.0))
            arrow.line(to: NSPoint(x: 12.4, y: 4.1))
            arrow.line(to: NSPoint(x: 9.8, y: 8.0))
            arrow.line(to: NSPoint(x: 15.2, y: 8.0))
            arrow.close()

            color.setFill()
            arrow.fill()

            NSColor.white.withAlphaComponent(0.85).setStroke()
            arrow.lineWidth = 0.9
            arrow.lineJoinStyle = .round
            arrow.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}

// MARK: - 设置窗口

final class ColorPresetButton: NSButton {
    let presetColor: NSColor
    let isChineseIndicator: Bool

    init(color: NSColor, isChinese: Bool, frame: NSRect) {
        self.presetColor = color
        self.isChineseIndicator = isChinese
        super.init(frame: frame)
        title = ""
        isBordered = false
        setButtonType(.momentaryChange)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        if state == .on {
            let outerPath = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5))
            NSColor.labelColor.setStroke()
            outerPath.lineWidth = 2
            outerPath.stroke()
        }

        let colorPath = NSBezierPath(ovalIn: bounds.insetBy(dx: 4, dy: 4))
        presetColor.withAlphaComponent(isEnabled ? 1.0 : 0.3).setFill()
        colorPath.fill()
        NSColor.white.withAlphaComponent(0.85).setStroke()
        colorPath.lineWidth = 1
        colorPath.stroke()
    }
}

final class SettingsWindowController: NSWindowController {
    var onSettingsChanged: (() -> Void)?

    private static let colorPresets: [(name: String, color: NSColor)] = [
        ("红色", NSColor(red: 255/255, green: 69/255, blue: 58/255, alpha: 0.9)),
        ("橙色", NSColor(red: 255/255, green: 159/255, blue: 10/255, alpha: 0.9)),
        ("黄色", NSColor(red: 255/255, green: 214/255, blue: 10/255, alpha: 0.9)),
        ("绿色", NSColor(red: 50/255, green: 215/255, blue: 75/255, alpha: 0.9)),
        ("蓝色", NSColor(red: 10/255, green: 132/255, blue: 255/255, alpha: 0.9)),
        ("紫色", NSColor(red: 191/255, green: 90/255, blue: 242/255, alpha: 0.9)),
    ]

    private let indicatorModePopup = NSPopUpButton()
    private let displayModePopup = NSPopUpButton()
    private let chineseColorWell = NSColorWell()
    private let englishColorWell = NSColorWell()
    private let sizeSlider = NSSlider()
    private let sizeValueLabel = NSTextField(labelWithString: "")
    private var chinesePresetButtons: [ColorPresetButton] = []
    private var englishPresetButtons: [ColorPresetButton] = []

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "IMECursor 设置"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        updateControls()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        indicatorModePopup.addItems(withTitles: ["颜色模式", "文字模式"])
        indicatorModePopup.target = self
        indicatorModePopup.action = #selector(indicatorModeChanged)
        indicatorModePopup.widthAnchor.constraint(equalToConstant: 180).isActive = true

        displayModePopup.addItems(withTitles: ["始终显示", "随鼠标显隐"])
        displayModePopup.target = self
        displayModePopup.action = #selector(displayModeChanged)
        displayModePopup.widthAnchor.constraint(equalToConstant: 180).isActive = true

        chineseColorWell.toolTip = "自定义中文颜色"
        chineseColorWell.target = self
        chineseColorWell.action = #selector(chineseCustomColorChanged)

        englishColorWell.toolTip = "自定义英文颜色"
        englishColorWell.target = self
        englishColorWell.action = #selector(englishCustomColorChanged)

        sizeSlider.minValue = 8
        sizeSlider.maxValue = 40
        sizeSlider.isContinuous = true
        sizeSlider.target = self
        sizeSlider.action = #selector(sizeChanged)
        sizeSlider.widthAnchor.constraint(equalToConstant: 160).isActive = true
        sizeValueLabel.alignment = .right
        sizeValueLabel.widthAnchor.constraint(equalToConstant: 55).isActive = true

        let sizeControls = NSStackView(views: [sizeSlider, sizeValueLabel])
        sizeControls.orientation = .horizontal
        sizeControls.alignment = .centerY
        sizeControls.spacing = 10

        let resetButton = NSButton(
            title: "恢复默认设置",
            target: self,
            action: #selector(resetSettings)
        )

        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.distribution = .fill
        mainStack.spacing = 16
        mainStack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        mainStack.addArrangedSubview(makeRow(title: "指示器模式", control: indicatorModePopup))
        mainStack.addArrangedSubview(makeRow(title: "显示方式", control: displayModePopup))
        mainStack.addArrangedSubview(makeColorRow(isChinese: true))
        mainStack.addArrangedSubview(makeColorRow(isChinese: false))
        mainStack.addArrangedSubview(makeRow(title: "指示器大小", control: sizeControls))
        mainStack.addArrangedSubview(resetButton)

        contentView.addSubview(mainStack)
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: contentView.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    private func makeRow(title: String, control: NSView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.widthAnchor.constraint(equalToConstant: 100).isActive = true

        let row = NSStackView(views: [label, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        return row
    }

    private func makeColorRow(isChinese: Bool) -> NSStackView {
        let presetsStack = NSStackView()
        presetsStack.orientation = .horizontal
        presetsStack.alignment = .centerY
        presetsStack.spacing = 6

        for preset in Self.colorPresets {
            let button = ColorPresetButton(
                color: preset.color,
                isChinese: isChinese,
                frame: .zero
            )
            button.toolTip = preset.name
            button.target = self
            button.action = #selector(presetColorChanged(_:))
            button.widthAnchor.constraint(equalToConstant: 26).isActive = true
            button.heightAnchor.constraint(equalToConstant: 26).isActive = true
            presetsStack.addArrangedSubview(button)
            if isChinese {
                chinesePresetButtons.append(button)
            } else {
                englishPresetButtons.append(button)
            }
        }

        let well = isChinese ? chineseColorWell : englishColorWell
        well.widthAnchor.constraint(equalToConstant: 56).isActive = true
        well.heightAnchor.constraint(equalToConstant: 28).isActive = true
        let customLabel = NSTextField(labelWithString: "自定义")
        customLabel.alignment = .center
        customLabel.font = NSFont.systemFont(ofSize: 10)
        customLabel.textColor = .secondaryLabelColor

        let customStack = NSStackView(views: [well, customLabel])
        customStack.orientation = .vertical
        customStack.alignment = .centerX
        customStack.spacing = 2

        let controls = NSStackView(views: [presetsStack, customStack])
        controls.orientation = .horizontal
        controls.alignment = .centerY
        controls.spacing = 12

        return makeRow(title: isChinese ? "中文颜色" : "英文颜色", control: controls)
    }

    private func updateControls() {
        let settings = AppSettings.shared
        indicatorModePopup.selectItem(at: settings.indicatorMode == .color ? 0 : 1)
        displayModePopup.selectItem(at: settings.hideWhileTyping ? 1 : 0)
        chineseColorWell.color = settings.chineseColor
        englishColorWell.color = settings.englishColor
        sizeSlider.doubleValue = Double(settings.indicatorSize)
        sizeValueLabel.stringValue = "\(Int(settings.indicatorSize)) px"
        updateColorControlsEnabled()
        updatePresetSelection()
    }

    private func updateColorControlsEnabled() {
        let isColorMode = AppSettings.shared.indicatorMode == .color
        chineseColorWell.isEnabled = isColorMode
        englishColorWell.isEnabled = isColorMode
        for button in chinesePresetButtons + englishPresetButtons {
            button.isEnabled = isColorMode
            button.needsDisplay = true
        }
    }

    private func updatePresetSelection() {
        let settings = AppSettings.shared
        for button in chinesePresetButtons {
            button.state = colorsMatch(button.presetColor, settings.chineseColor) ? .on : .off
            button.needsDisplay = true
        }
        for button in englishPresetButtons {
            button.state = colorsMatch(button.presetColor, settings.englishColor) ? .on : .off
            button.needsDisplay = true
        }
    }

    private func colorsMatch(_ lhs: NSColor, _ rhs: NSColor) -> Bool {
        guard let lhs = lhs.usingColorSpace(.deviceRGB),
              let rhs = rhs.usingColorSpace(.deviceRGB) else { return false }
        return abs(lhs.redComponent - rhs.redComponent) < 0.01
            && abs(lhs.greenComponent - rhs.greenComponent) < 0.01
            && abs(lhs.blueComponent - rhs.blueComponent) < 0.01
            && abs(lhs.alphaComponent - rhs.alphaComponent) < 0.01
    }

    @objc private func indicatorModeChanged() {
        AppSettings.shared.indicatorMode = indicatorModePopup.indexOfSelectedItem == 0 ? .color : .text
        updateColorControlsEnabled()
        onSettingsChanged?()
    }

    @objc private func displayModeChanged() {
        AppSettings.shared.hideWhileTyping = displayModePopup.indexOfSelectedItem == 1
        onSettingsChanged?()
    }

    @objc private func presetColorChanged(_ sender: ColorPresetButton) {
        if sender.isChineseIndicator {
            AppSettings.shared.chineseColor = sender.presetColor
        } else {
            AppSettings.shared.englishColor = sender.presetColor
        }
        updateControls()
        onSettingsChanged?()
    }

    @objc private func chineseCustomColorChanged() {
        AppSettings.shared.chineseColor = chineseColorWell.color
        updatePresetSelection()
        onSettingsChanged?()
    }

    @objc private func englishCustomColorChanged() {
        AppSettings.shared.englishColor = englishColorWell.color
        updatePresetSelection()
        onSettingsChanged?()
    }

    @objc private func sizeChanged() {
        let size = CGFloat(sizeSlider.intValue)
        AppSettings.shared.indicatorSize = size
        sizeValueLabel.stringValue = "\(Int(size)) px"
        onSettingsChanged?()
    }

    @objc private func resetSettings() {
        AppSettings.shared.resetIndicatorSettings()
        updateControls()
        onSettingsChanged?()
    }
}

// MARK: - 主程序

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var isEnabled = true
    private var currentIsChinese = false
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        settingsWindowController = SettingsWindowController()
        settingsWindowController?.onSettingsChanged = { [weak self] in
            self?.applySettings()
        }

        setupStatusBar()
        startListening()

        print("[IMECursor] 启动浮动指示器...")
        CursorIndicatorManager.shared.start()

        updateCursorColor()

        print("[IMECursor] 已启动")
        print("[IMECursor] 当前输入法: \(InputSourceManager.currentSourceID() ?? "未知")")
    }

    func applicationWillTerminate(_ notification: Notification) {
        CursorIndicatorManager.shared.stop()
        print("[IMECursor] 已退出")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.isVisible = true

        if let button = statusItem.button {
            button.title = ""
            button.image = MenuBarIconRenderer.make(isChinese: false)
            button.imagePosition = .imageOnly
            button.toolTip = "IMECursor - 输入法指示器"
        }

        let menu = NSMenu()
        let toggleItem = NSMenuItem(title: "启用指示器", action: #selector(toggleEnabled), keyEquivalent: "")
        toggleItem.state = .on
        menu.addItem(toggleItem)

        let launchItem = NSMenuItem(title: "开机自启", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.tag = 200
        menu.addItem(launchItem)

        menu.addItem(NSMenuItem(
            title: "设置…",
            action: #selector(showSettings),
            keyEquivalent: ","
        ))

        menu.addItem(NSMenuItem.separator())

        let infoItem = NSMenuItem(title: "当前: 检测中...", action: nil, keyEquivalent: "")
        infoItem.tag = 100
        menu.addItem(infoItem)
        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
        updateLaunchAtLoginState()
    }

    private func updateLaunchAtLoginState() {
        guard let item = statusItem.menu?.item(withTag: 200) else { return }
        item.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        let service = SMAppService.mainApp

        if service.status == .enabled {
            service.unregister { [weak self] error in
                DispatchQueue.main.async {
                    if let error = error {
                        self?.showSettingsError("无法关闭开机自启", error: error)
                    }
                    self?.updateLaunchAtLoginState()
                }
            }
        } else {
            do {
                try service.register()
                if service.status == .requiresApproval {
                    showSettingsMessage("请在「系统设置 → 通用 → 登录项与扩展」中允许 IMECursor。")
                }
            } catch {
                showSettingsError("无法开启开机自启", error: error)
            }
            updateLaunchAtLoginState()
        }
    }

    @objc private func showSettings() {
        settingsWindowController?.show()
    }

    private func applySettings() {
        statusItem.button?.image = MenuBarIconRenderer.make(isChinese: currentIsChinese)
        CursorIndicatorManager.shared.applySettings()
    }

    private func showSettingsError(_ message: String, error: Error) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func showSettingsMessage(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "需要系统授权"
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func startListening() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(inputSourceDidChange),
            name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil
        )
    }

    @objc private func inputSourceDidChange() {
        updateCursorColor()
    }

    private func updateCursorColor() {
        guard isEnabled else { return }
        guard let sourceID = InputSourceManager.currentSourceID() else { return }
        let sourceName = InputSourceManager.currentSourceName() ?? sourceID
        let isChinese = InputSourceManager.isChineseInputSource(sourceID)
        currentIsChinese = isChinese

        print("[IMECursor] 输入法: \(sourceName) (\(sourceID)) → \(isChinese ? "中文" : "英文")")

        DispatchQueue.main.async {
            self.statusItem.button?.image = MenuBarIconRenderer.make(isChinese: isChinese)
            self.statusItem.button?.toolTip = "IMECursor - 当前：\(sourceName)"
            self.statusItem.button?.setAccessibilityLabel("IMECursor，当前输入法：\(sourceName)")
            if let infoItem = self.statusItem.menu?.item(withTag: 100) {
                infoItem.title = "当前: \(sourceName)"
            }
        }

        CursorIndicatorManager.shared.updateColor(isChinese: isChinese)
    }

    @objc private func toggleEnabled(_ sender: NSMenuItem) {
        isEnabled.toggle()
        sender.state = isEnabled ? .on : .off
        if isEnabled {
            CursorIndicatorManager.shared.start()
            updateCursorColor()
        } else {
            CursorIndicatorManager.shared.stop()
        }
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - 入口

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
