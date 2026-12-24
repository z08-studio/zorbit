import AppKit
import OrbitCore
import OrbitKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    let tryDial: () -> Void
    let close: () -> Void
    @State private var edition = Edition()

    var body: some View {
        HStack(spacing: 0) {
            cover
            controls
        }
        .fixedSize()
        .background(Color(nsColor: .windowBackgroundColor))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            edition = Edition()
            preferences.sync()
        }
    }

    private var cover: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 36)
            CoverArt(edition: edition, centerArt: preferences.centerArt)
                .frame(width: 226, height: 226)
                .accessibilityHidden(true)
                .padding(.horizontal, 4)
            Spacer(minLength: 12)
            VStack(alignment: .leading, spacing: 6) {
                Text("zOrbit")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .tracking(-0.8)
                Text("z08 studio   /   v\(preferences.version)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
            }
            .padding(.horizontal, 27)
            .padding(.bottom, 27)
        }
        .frame(width: 234)
        .foregroundStyle(.white)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.20, blue: 0.25),
                    Color(red: 0.04, green: 0.075, blue: 0.13),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(localized("Switch apps", "切换应用")).font(.system(size: 23, weight: .semibold))
            HStack {
                Text(localized("Shortcut", "快捷键"))
                Spacer()
                Picker(
                    localized("Shortcut", "快捷键"),
                    selection: Binding(
                        get: { preferences.selection }, set: preferences.select)
                ) {
                    ForEach(Shortcut.allCases, id: \.rawValue) { key in
                        Text(key.label).tag(key)
                    }
                }
                .labelsHidden()
                .frame(width: 143)
            }
            guidance
            Divider()
            ordering
            HStack {
                Text(localized("Center artwork", "圆心图案"))
                Spacer()
                Picker(localized("Center artwork", "圆心图案"), selection: $preferences.centerArt) {
                    Text(localized("Ink Mountains", "青山入墨")).tag(CenterArt.ink)
                    Text(localized("Paper Eclipse", "纸雕日蚀")).tag(CenterArt.paper)
                    Text(localized("Daily Landscape", "每日风景")).tag(CenterArt.daylight)
                }
                .labelsHidden()
                .frame(width: 143)
            }
            choices
            switchRow(
                localized("Select with pointer movement", "移动指针选择应用"),
                isOn: $preferences.pointerEnabled)
            switchRow(
                localized("Launch at login", "登录时启动"),
                isOn: Binding(get: { preferences.login }, set: preferences.setLogin))
            if preferences.approval {
                Button(localized("Review Login Items…", "检查登录项…")) {
                    SMAppService.openSystemSettingsLoginItems()
                }.buttonStyle(.link)
            }
            if let message = preferences.message { Text(message).font(.callout).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
            Text(
                localized(
                    "Find zOrbit in the menu bar after closing this window.",
                    "关闭此窗口后，可从菜单栏重新打开 zOrbit。")
            )
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(localized("Try zOrbit", "试用圆盘"), action: tryDial)
                Spacer()
                Button(localized("Done", "完成"), action: close)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
        }
        .font(.system(size: 13))
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(.horizontal, 28)
        .padding(.top, 40)
        .padding(.bottom, 26)
        .frame(width: 370, alignment: .topLeading)
        .frame(minHeight: 390)
    }

    @ViewBuilder private var choices: some View {
        VStack(alignment: .leading, spacing: 6) {
            switchRow(localized("Choose individual windows", "选择应用窗口"), isOn: $preferences.windowSelection)
            Text(
                localized(
                    "Use ↑ ↓ to choose a window, or click the count and then a title.",
                    "按 ↑ ↓ 选窗口，或先点圆心的窗口数，再点标题切换。")
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        VStack(alignment: .leading, spacing: 6) {
            switchRow(
                localized("Choose ChatGPT sessions", "选择 ChatGPT 会话"), isOn: $preferences.chatGPTSessions)
            Text(
                localized(
                    "Use ↑ ↓ for recent chats in the ChatGPT sidebar. Working Codex sessions come first.",
                    "按 ↑ ↓ 选择 ChatGPT 侧栏的最近会话，运行中的 Codex 任务优先。")
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        if (preferences.windowSelection || preferences.chatGPTSessions) && !preferences.hasAccessibility
            && preferences.failure != .accessibility
        {
            VStack(alignment: .leading, spacing: 6) {
                Text(
                    localized(
                        "Allow Accessibility to choose windows or sessions. App switching still works.",
                        "选择窗口或会话需要辅助功能权限。未授权时仍可切换应用。"))
                Button(localized("Enable Accessibility…", "允许辅助功能…")) {
                    preferences.requestAccessibility()
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ordering: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(localized("App order", "应用排序"))
                Spacer()
                Picker(localized("App order", "应用排序"), selection: $preferences.switchOrder) {
                    Text(localized("Smart", "智能排序")).tag(SwitchOrder.smart)
                    Text(localized("Most recent", "最近使用")).tag(SwitchOrder.recent)
                    Text(localized("Fixed positions", "固定方位")).tag(SwitchOrder.fixed)
                }
                .labelsHidden()
                .frame(width: 143)
            }
            Text(orderExplanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var orderExplanation: String {
        switch preferences.switchOrder {
        case .smart:
            return localized(
                "The previous app comes first. Frequent destinations from this app move up the list.",
                "第一格是上个应用。接下来优先显示常用搭配，再按最近使用排列。")
        case .recent:
            return localized(
                "After the previous app, continue in order of last use.",
                "从上个应用开始，按最近使用的先后顺序排列。")
        case .fixed:
            return localized(
                "Keep icons in place and start on the previous app.",
                "图标保持原有方位，从上个应用所在的位置开始。")
        }
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
        }
    }

    @ViewBuilder private var guidance: some View {
        VStack(alignment: .leading, spacing: 8) {
            if preferences.paused {
                Text(
                    localized(
                        "The shortcut is paused. The menu bar still opens the dial.",
                        "快捷键已暂停，你仍可从菜单栏打开圆盘。"))
                Button(localized("Resume", "恢复使用")) { preferences.togglePaused() }
            } else if let issue = preferences.issue {
                Text(issue).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if preferences.failure == .accessibility {
                        Button(localized("Enable Accessibility…", "允许辅助功能…")) {
                            preferences.requestAccessibility()
                        }
                    }
                    Button(localized("Retry", "重试")) { preferences.apply() }
                }
            } else if let key = preferences.actual {
                let mod = key.modifierLabel
                Text(
                    localized(
                        "Hold \(mod) and tap \(key.keyLabel) to browse. Release \(mod) to switch.",
                        "按住 \(mod)，轻按 \(key.keyLabel) 逐个选择。松开 \(mod) 即可切换。")
                )
                .fixedSize(horizontal: false, vertical: true)
                Text(localized("Add Shift to reverse. Esc cancels.", "同时按 Shift 反向选择。按 Esc 取消。"))
                if key == .commandTab {
                    Text(
                        localized(
                            "Pause or quit zOrbit to restore the system switcher.",
                            "暂停或退出 zOrbit 即可恢复系统切换器。")
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

/// Show the selected artwork with a single satellite in the rim.
private struct CoverArt: NSViewRepresentable {
    let edition: Edition
    let centerArt: CenterArt
    func makeCoordinator() -> Cache { Cache() }
    final class Cache {
        var current: Edition?
        var art: CenterArt?
    }
    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        return view
    }
    func updateNSView(_ view: NSImageView, context: Context) {
        if context.coordinator.current == edition && context.coordinator.art == centerArt { return }
        view.image = DialRenderer().cover(edition: edition, centerArt: centerArt)
        context.coordinator.current = edition
        context.coordinator.art = centerArt
    }
}
