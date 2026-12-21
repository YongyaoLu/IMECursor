import Cocoa
import Carbon
import CoreGraphics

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

// MARK: - 浮动色点指示器

class CursorIndicatorManager {
    private var indicatorWindow: NSWindow?
    private var trackingTimer: Timer?

    static let shared = CursorIndicatorManager()

    func start() {
        createIndicatorWindow()
        startTracking()
    }

    func stop() {
        trackingTimer?.invalidate()
        trackingTimer = nil
        indicatorWindow?.orderOut(nil)
        indicatorWindow = nil
    }

    func updateColor(isChinese: Bool) {
        guard let contentView = indicatorWindow?.contentView as? IndicatorView else { return }
        contentView.indicatorColor = isChinese
            ? NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 0.9)
            : NSColor(red: 0.2, green: 0.78, blue: 0.35, alpha: 0.9)
        contentView.needsDisplay = true
    }

    private func createIndicatorWindow() {
        let size: CGFloat = 16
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

            // macOS 在输入文字时会自动隐藏鼠标指针，指示器也跟随隐藏；
            // 移动鼠标后，与系统指针一起恢复显示。
            let lastKeyDown = CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: .keyDown
            )
            let lastMouseMoved = CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: .mouseMoved
            )
            let shouldHide = lastKeyDown < lastMouseMoved

            if shouldHide {
                if window.isVisible { window.orderOut(nil) }
                return
            }

            let loc = NSEvent.mouseLocation
            window.setFrameOrigin(NSPoint(x: loc.x + 12, y: loc.y - 24))
            if !window.isVisible { window.orderFront(nil) }
        }
    }
}

class IndicatorView: NSView {
    var indicatorColor: NSColor = NSColor(red: 0.2, green: 0.78, blue: 0.35, alpha: 0.9) {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
        indicatorColor.setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.8).setStroke()
        path.lineWidth = 1.5
        path.stroke()
    }
}

// MARK: - 主程序

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var isEnabled = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusBar()
        startListening()

        print("[IMECursor] 启动浮动指示器...")
        CursorIndicatorManager.shared.start()

        updateCursorColor()

        print("[IMECursor] 已启动")
        print("[IMECursor] 当前输入法: \(InputSourceManager.currentSourceID() ?? "未知")")
        print("[IMECursor] 切换输入法试试，观察光标旁的色点变化")
    }

    func applicationWillTerminate(_ notification: Notification) {
        CursorIndicatorManager.shared.stop()
        print("[IMECursor] 已退出")
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.isVisible = true

        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "keyboard",
                accessibilityDescription: "IMECursor"
            )
            button.image?.isTemplate = true
            button.imagePosition = .imageLeading
            button.title = "中"
            button.font = NSFont.systemFont(ofSize: 13, weight: .medium)
            button.toolTip = "IMECursor - 输入法指示器"
        }

        let menu = NSMenu()
        let toggleItem = NSMenuItem(title: "启用", action: #selector(toggleEnabled), keyEquivalent: "")
        toggleItem.state = .on
        menu.addItem(toggleItem)
        menu.addItem(NSMenuItem.separator())

        let infoItem = NSMenuItem(title: "当前: 检测中...", action: nil, keyEquivalent: "")
        infoItem.tag = 100
        menu.addItem(infoItem)
        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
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

        print("[IMECursor] 输入法: \(sourceName) (\(sourceID)) → \(isChinese ? "中文🔴" : "英文🟢")")

        DispatchQueue.main.async {
            self.statusItem.button?.title = isChinese ? "中" : "EN"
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
            updateCursorColor()
            CursorIndicatorManager.shared.start()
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
