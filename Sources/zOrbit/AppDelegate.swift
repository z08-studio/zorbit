import AppKit
import OrbitCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let driver = ShortcutDriver()
    private lazy var controller = SwitchController(driver: driver)
    private lazy var preferences = Preferences(driver: driver, controller: controller)
    private var status: NSStatusItem?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let running = NSRunningApplication.current
        if let bundle = Bundle.main.bundleIdentifier,
            let original = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
                .first(where: { $0.processIdentifier != running.processIdentifier && !$0.isTerminated })
        {
            _ = original.activate(options: [])
            NSApp.terminate(nil)
            return
        }
        installAppMenu()
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.status = status
        preferences.onChange = { [weak self] in
            self?.updateMenu()
            DispatchQueue.main.async { [weak self] in self?.fitWindow() }
        }
        updateMenu()
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "welcomed") || preferences.failure != nil {
            defaults.set(true, forKey: "welcomed")
            showSettings()
        }
    }

    private func installAppMenu() {
        let main = NSMenu()
        let appMenu = NSMenu(title: "zOrbit")
        appMenu.addItem(
            withTitle: localized("Settings…", "设置…"), action: #selector(showSettings),
            keyEquivalent: ","
        ).target = self
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: localized("Close Window", "关闭窗口"),
            action: #selector(closeWindow), keyEquivalent: "w"
        ).target = self
        appMenu.addItem(
            withTitle: localized("Quit zOrbit", "退出 zOrbit"),
            action: #selector(quit), keyEquivalent: "q"
        ).target = self
        let root = NSMenuItem()
        main.addItem(root)
        main.setSubmenu(appMenu, for: root)
        NSApp.mainMenu = main
    }

    private func updateMenu() {
        let paused = preferences.paused
        status?.button?.image = menuIcon(paused: paused)
        status?.button?.toolTip = "zOrbit  ·  \(preferences.summary)"
        status?.button?.setAccessibilityLabel("zOrbit")
        let menu = NSMenu()
        func add(_ text: String, _ selector: Selector, key: String = "") {
            menu.addItem(withTitle: text, action: selector, keyEquivalent: key).target = self
        }
        let heading = NSMenuItem(title: "zOrbit   \(preferences.summary)", action: nil, keyEquivalent: "")
        menu.addItem(heading)
        if preferences.failure != nil {
            add(localized("Check shortcut…", "检查快捷键…"), #selector(showSettings))
        }
        if let message = preferences.message {
            menu.addItem(NSMenuItem(title: message, action: nil, keyEquivalent: ""))
        }
        add(localized("Show switcher", "打开圆盘"), #selector(openPicker))
        add(
            paused ? localized("Resume shortcut", "恢复快捷键") : localized("Pause shortcut", "暂停快捷键"),
            #selector(pause))
        menu.addItem(.separator())
        add(localized("Settings…", "设置…"), #selector(showSettings), key: ",")
        add(localized("Quit zOrbit", "退出 zOrbit"), #selector(quit), key: "q")
        status?.menu = menu
    }

    private func menuIcon(paused: Bool) -> NSImage {
        let icon = NSImage(size: NSSize(width: 20, height: 20))
        icon.lockFocus()
        NSColor.black.set()
        let path = NSBezierPath()
        path.appendArc(
            withCenter: NSPoint(x: 10, y: 10), radius: 7.5,
            startAngle: 64, endAngle: 367, clockwise: false)
        path.lineCapStyle = .round
        path.lineWidth = 1.55
        path.stroke()
        NSBezierPath(ovalIn: NSRect(x: 13.7, y: 12, width: 4.5, height: 4.5)).fill()
        if paused {
            NSRect(x: 7.6, y: 7, width: 1.7, height: 6).fill()
            NSRect(x: 10.7, y: 7, width: 1.7, height: 6).fill()
        } else {
            NSBezierPath(ovalIn: NSRect(x: 6.3, y: 6.3, width: 7.4, height: 7.4)).fill()
        }
        icon.unlockFocus()
        icon.isTemplate = true
        return icon
    }

    @objc private func pause() { preferences.togglePaused() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func closeWindow() { window?.close() }
    @objc private func openPicker() {
        if window?.isKeyWindow == true { window?.orderOut(nil) }
        DispatchQueue.main.async { [weak self] in self?.controller.showPicker() }
    }

    @objc func showSettings() {
        controller.cancel()
        preferences.sync()
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 604, height: 390),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = localized("zOrbit Settings", "zOrbit 设置")
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.isMovableByWindowBackground = true
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            let host = NSHostingView(
                rootView: SettingsView(
                    preferences: preferences, tryDial: { [weak self] in self?.openPicker() },
                    close: { [weak self] in self?.closeWindow() }))
            host.sizingOptions = [.intrinsicContentSize]
            window.contentView = host
            self.window = window
            fitWindow()
            window.center()
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func fitWindow() {
        guard let window, let view = window.contentView else { return }
        let fit = view.fittingSize
        guard fit.width > 0, fit.height > 0 else { return }
        window.setContentSize(NSSize(width: ceil(fit.width), height: ceil(fit.height)))
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.cancel()
        driver.stop()
        if let status { NSStatusBar.system.removeStatusItem(status) }
    }
}
