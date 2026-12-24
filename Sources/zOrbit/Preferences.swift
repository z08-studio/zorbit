import AppKit
import ApplicationServices
import OrbitCore
import ServiceManagement
import SwiftUI

@MainActor
final class Preferences: ObservableObject {
    @Published private(set) var selection: Shortcut
    @Published private(set) var actual: Shortcut?
    @Published private(set) var failure: ShortcutDriver.Failure?
    @Published private(set) var paused = false
    @Published private(set) var login = false
    @Published private(set) var approval = false
    @Published private(set) var message: String?
    @Published private(set) var hasAccessibility = false
    @Published var centerArt: CenterArt {
        didSet {
            defaults.set(centerArt.rawValue, forKey: "centerArt")
            controller.centerArt = centerArt
        }
    }
    @Published var windowSelection: Bool {
        didSet {
            defaults.set(windowSelection, forKey: "windowSelection")
            controller.windowSelection = windowSelection
            syncAccessibility(forceUpdate: true)
        }
    }
    @Published var chatGPTSessions: Bool {
        didSet {
            defaults.set(chatGPTSessions, forKey: "chatGPTSessions")
            controller.chatGPTSessions = chatGPTSessions
            syncAccessibility(forceUpdate: true)
        }
    }
    @Published var switchOrder: SwitchOrder {
        didSet {
            defaults.set(switchOrder.rawValue, forKey: "switchOrder")
            controller.switchOrder = switchOrder
        }
    }
    @Published var pointerEnabled: Bool {
        didSet {
            defaults.set(pointerEnabled, forKey: "pointerSelection")
            controller.pointerEnabled = pointerEnabled
        }
    }
    var onChange: (() -> Void)?
    let controller: SwitchController
    private let defaults = UserDefaults.standard
    private let driver: ShortcutDriver
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Dev"

    init(driver: ShortcutDriver, controller: SwitchController) {
        self.driver = driver
        self.controller = controller
        self.selection = Shortcut(rawValue: defaults.string(forKey: "shortcut") ?? "") ?? .optionTab
        self.centerArt = CenterArt(rawValue: defaults.string(forKey: "centerArt") ?? "") ?? .standard
        self.switchOrder = SwitchOrder(rawValue: defaults.string(forKey: "switchOrder") ?? "") ?? .standard
        self.pointerEnabled = defaults.object(forKey: "pointerSelection") as? Bool ?? true
        self.windowSelection = defaults.bool(forKey: "windowSelection")
        self.chatGPTSessions = defaults.bool(forKey: "chatGPTSessions")
        controller.switchOrder = switchOrder
        controller.centerArt = centerArt
        controller.pointerEnabled = pointerEnabled
        controller.windowSelection = windowSelection
        controller.chatGPTSessions = chatGPTSessions
        syncAccessibility()
        driver.statusChanged = { [weak self] in self?.readDriver() }
        controller.activationFailed = { [weak self] in
            self?.message = localized("The app could not be activated. Try again.", "未能激活应用，请重试。")
            self?.onChange?()
        }
        controller.windowFailed = { [weak self] in
            self?.message = localized(
                "The selected window is no longer available. Try again.",
                "选中的窗口已不可用，请重新选择。")
            self?.syncAccessibility(forceUpdate: true)
        }
        controller.sessionFailed = { [weak self] in
            self?.message = localized(
                "That session is no longer available. Check the ChatGPT sidebar.",
                "无法打开该会话，请检查 ChatGPT 侧栏。")
            self?.syncAccessibility(forceUpdate: true)
        }
        refreshLogin()
        apply()
    }

    func select(_ shortcut: Shortcut) {
        selection = shortcut
        defaults.set(shortcut.rawValue, forKey: "shortcut")
        paused = false
        apply()
    }
    func togglePaused() {
        paused.toggle()
        apply()
    }
    func apply() {
        controller.cancel()
        message = nil
        if paused { driver.stop() } else { driver.start(selection) }
        readDriver()
    }
    private func readDriver() {
        actual = driver.active
        failure = paused ? nil : driver.failure
        onChange?()
    }

    func sync() {
        refreshLogin()
        syncAccessibility()
        if actual == .commandTab && !AXIsProcessTrusted() { apply() }
    }

    private func syncAccessibility(forceUpdate: Bool = false) {
        let authorized = (windowSelection || chatGPTSessions) && AXIsProcessTrusted()
        guard forceUpdate || authorized != hasAccessibility else { return }
        hasAccessibility = authorized
        onChange?()
    }

    var summary: String {
        if paused { return localized("Shortcut paused", "快捷键已暂停") }
        if let actual { return actual.label }
        return localized("No shortcut available", "没有可用的快捷键")
    }

    var issue: String? {
        guard let failure else { return nil }
        let reason: String
        switch failure {
        case .accessibility:
            reason = localized(
                "Enable Accessibility for zOrbit to use ⌘ Tab. Then retry.",
                "请在辅助功能中允许 zOrbit，再重试 ⌘ Tab。")
        case .conflict:
            reason = localized("The selected shortcut is in use.", "所选快捷键已被占用。")
        case .unavailable:
            reason = localized("macOS did not allow the ⌘ Tab override.", "macOS 未允许接管 ⌘ Tab。")
        case .interrupted:
            reason = localized("macOS stopped the ⌘ Tab override.", "macOS 已中断 ⌘ Tab 接管。")
        }
        if let actual {
            return reason + localized(" Using \(actual.label) for now.", " 当前使用 \(actual.label)。")
        }
        return reason + localized(" Open the dial from the menu bar.", " 可从菜单栏打开圆盘。")
    }

    func requestAccessibility() {
        guard selection == .commandTab || windowSelection || chatGPTSessions else { return }
        if AXIsProcessTrusted() {
            syncAccessibility()
            if selection == .commandTab && !paused { apply() }
            return
        }
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private func refreshLogin() {
        let status = SMAppService.mainApp.status
        login = status == .enabled || status == .requiresApproval
        approval = status == .requiresApproval
    }
    func setLogin(_ enabled: Bool) {
        message = nil
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            message = localized(
                "Couldn’t change login settings. Check Login Items in System Settings.",
                "无法更改登录设置，请检查系统设置中的登录项。")
        }
        refreshLogin()
    }
}
