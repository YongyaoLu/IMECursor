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

    static let defaultChineseColor = NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 0.9)
    static let defaultEnglishColor = NSColor(red: 0.2, green: 0.78, blue: 0.35, alpha: 0.9)

    private enum Keys {
        static let hideWhileTyping = "indicator.hideWhileTyping"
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

    var indicatorSize: CGFloat {
        get {
            let value = defaults.object(forKey: Keys.indicatorSize) as? Double ?? 16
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
        indicatorSize = 16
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

// MARK: - 浮动色点指示器

class CursorIndicatorManager {
    private var indicatorWindow: NSWindow?
    private var trackingTimer: Timer?
    private var isChinese = false

    static let shared = CursorIndicatorManager()

    func start() {
        if indicatorWindow == nil { createIndicatorWindow() }
        if trackingTimer == nil { startTracking() }
        refreshColor()
    }

    func stop() {
        trackingTimer?.invalidate()
        trackingTimer = nil
        indicatorWindow?.orderOut(nil)
        indicatorWindow = nil
    }

    func updateColor(isChinese: Bool) {
        self.isChinese = isChinese
        refreshColor()
    }

    func applySettings() {
        guard let window = indicatorWindow else { return }
        let size = AppSettings.shared.indicatorSize
        if window.frame.width != size || window.frame.height != size {
            window.setContentSize(NSSize(width: size, height: size))
            window.contentView?.frame = NSRect(x: 0, y: 0, width: size, height: size)
        }
        refreshColor()
    }

    private func refreshColor() {
        guard let contentView = indicatorWindow?.contentView as? IndicatorView else { return }
        contentView.indicatorColor = isChinese
            ? AppSettings.shared.chineseColor
            : AppSettings.shared.englishColor
        contentView.needsDisplay = true
    }

    private func createIndicatorWindow() {
        let size = AppSettings.shared.indicatorSize
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: size, height: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]

        let view = IndicatorView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        window.contentView = view
        indicatorWindow = window
    }

    private func startTracking() {
        trackingTimer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { [weak self] _ in
            guard let self = self, let window = self.indicatorWindow else { return }

            // 可选择让指示器跟随系统鼠标指针，在输入时隐藏。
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
            let offset = AppSettings.shared.indicatorSize
            window.setFrameOrigin(NSPoint(x: loc.x + 12, y: loc.y - offset - 8))
            if !window.isVisible { window.orderFront(nil) }
        }
    }
}

class IndicatorView: NSView {
    var indicatorColor: NSColor = AppSettings.defaultEnglishColor {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let inset = max(1.5, bounds.width * 0.12)
        let path = NSBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset))
        indicatorColor.setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.8).setStroke()
        path.lineWidth = max(1.0, bounds.width * 0.075)
        path.stroke()
    }
}

// MARK: - 菜单栏图标

enum MenuBarIconRenderer {
    static func make(isChinese: Bool) -> NSImage {
        let configuredColor = isChinese
            ? AppSettings.shared.chineseColor
            : AppSettings.shared.englishColor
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

final class SettingsWindowController: NSWindowController {
    var onSettingsChanged: (() -> Void)?

    private let hideWhileTypingCheckbox = NSButton()
    private let chineseColorWell = NSColorWell()
    private let englishColorWell = NSColorWell()
    private let sizeSlider = NSSlider()
    private let sizeValueLabel = NSTextField(labelWithString: "")

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 275),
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

        hideWhileTypingCheckbox.setButtonType(.switch)
        hideWhileTypingCheckbox.title = "输入文字时隐藏颜色指示器"
        hideWhileTypingCheckbox.frame = NSRect(x: 24, y: 220, width: 340, height: 24)
        hideWhileTypingCheckbox.target = self
        hideWhileTypingCheckbox.action = #selector(hideWhileTypingChanged)
        contentView.addSubview(hideWhileTypingCheckbox)

        addLabel("中文指示器颜色", y: 166, to: contentView)
        chineseColorWell.frame = NSRect(x: 170, y: 163, width: 64, height: 28)
        chineseColorWell.target = self
        chineseColorWell.action = #selector(colorChanged)
        contentView.addSubview(chineseColorWell)

        addLabel("英文指示器颜色", y: 116, to: contentView)
        englishColorWell.frame = NSRect(x: 170, y: 113, width: 64, height: 28)
        englishColorWell.target = self
        englishColorWell.action = #selector(colorChanged)
        contentView.addSubview(englishColorWell)

        addLabel("指示器大小", y: 66, to: contentView)
        sizeSlider.frame = NSRect(x: 170, y: 68, width: 145, height: 24)
        sizeSlider.minValue = 8
        sizeSlider.maxValue = 40
        sizeSlider.isContinuous = true
        sizeSlider.target = self
        sizeSlider.action = #selector(sizeChanged)
        contentView.addSubview(sizeSlider)

        sizeValueLabel.frame = NSRect(x: 323, y: 66, width: 52, height: 24)
        sizeValueLabel.alignment = .right
        contentView.addSubview(sizeValueLabel)

        let resetButton = NSButton(
            title: "恢复默认设置",
            target: self,
            action: #selector(resetSettings)
        )
        resetButton.frame = NSRect(x: 20, y: 16, width: 120, height: 30)
        contentView.addSubview(resetButton)
    }

    private func addLabel(_ title: String, y: CGFloat, to view: NSView) {
        let label = NSTextField(labelWithString: title)
        label.frame = NSRect(x: 24, y: y, width: 140, height: 24)
        view.addSubview(label)
    }

    private func updateControls() {
        let settings = AppSettings.shared
        hideWhileTypingCheckbox.state = settings.hideWhileTyping ? .on : .off
        chineseColorWell.color = settings.chineseColor
        englishColorWell.color = settings.englishColor
        sizeSlider.doubleValue = Double(settings.indicatorSize)
        sizeValueLabel.stringValue = "\(Int(settings.indicatorSize)) px"
    }

    @objc private func hideWhileTypingChanged() {
        AppSettings.shared.hideWhileTyping = hideWhileTypingCheckbox.state == .on
        onSettingsChanged?()
    }

    @objc private func colorChanged() {
        AppSettings.shared.chineseColor = chineseColorWell.color
        AppSettings.shared.englishColor = englishColorWell.color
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
