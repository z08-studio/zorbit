import ApplicationServices
import Foundation
import OrbitCore

/// One provider per highlighted application. Keep native handles inside the
/// provider and pass only display data and snapshot indices to the dial.
protocol SessionSource: Actor {
    func discover() async -> [SessionPicker.Session]
    func open(_ index: Int) -> Bool
}

enum ApplicationSessions {
    static func supports(_ bundleID: String?) -> Bool { bundleID == "com.openai.codex" }

    static func source(for bundleID: String?, pid: pid_t) -> (any SessionSource)? {
        supports(bundleID) ? ChatGPTSessions(pid: pid) : nil
    }
}

/// ChatGPT exposes Codex and chat destinations as buttons in the same sidebar.
/// Only inspect that navigation landmark, never the conversation or local files.
private actor ChatGPTSessions: SessionSource {
    private struct Destination {
        let button: AXUIElement
        let session: SessionPicker.Session
    }

    private let pid: pid_t
    private var targets = [Destination]()
    private static let limit = 8
    private static let recentHeadings: Set<String> = [
        "recents", "recent", "recent chats", "最近", "最近使用", "最近会话", "最近的聊天", "最近聊天", "近期",
    ]
    private static let workingLabels = [
        "Working", "Running", "正在运行", "运行中", "正在处理", "工作中", "正在工作", "处理中", "进行中",
    ]

    init(pid: pid_t) { self.pid = pid }

    func discover() async -> [SessionPicker.Session] {
        guard targets.isEmpty, pid > 0, pid != getpid(), AXIsProcessTrusted() else { return [] }
        let query = SidebarQuery(pid: pid)
        // Electron may still be attaching its Accessibility tree on the first
        // request. A single retry shares the original deadline and cancels on Tab.
        var navigation = query.navigation()
        if navigation == nil, query.ready {
            try? await Task.sleep(for: .milliseconds(45))
            navigation = query.navigation()
        }
        guard let sidebar = navigation, query.ready else { return [] }
        var working = [AXUIElement]()
        for label in Self.workingLabels {
            for status in query.search(sidebar, "AXAnyTypeSearchKey", limit: 24, text: label) {
                guard query.string(status, "AXSubrole") == "AXApplicationStatus",
                    query.contains(status, in: sidebar),
                    query.label(status) == label,
                    let button = query.parent(status), !working.contains(button)
                else { continue }
                working.append(button)
            }
        }

        // Start with Recents. A task can also appear under its project or
        // in a pinned section. Prefer its Recents button when both exist.
        var recent = [Destination]()
        for heading in query.search(sidebar, "AXHeadingSearchKey", limit: 32).reversed() {
            guard query.contains(heading, in: sidebar),
                Self.recentHeadings.contains(query.label(heading).lowercased()),
                let section = query.parent(heading),
                let list = query.search(section, "AXListSearchKey", limit: 1).first,
                query.contains(list, in: section)
            else { continue }
            for button in query.search(list, "AXButtonSearchKey", limit: 48) {
                guard let title = query.sessionTitle(button, in: list) else { continue }
                recent.append(
                    Destination(
                        button: button, session: .init(title: title, isWorking: working.contains(button))))
                if recent.count == Self.limit { break }
            }
            break
        }
        var active = recent.filter(\.session.isWorking)
        for button in working where !recent.contains(where: { $0.button == button }) {
            guard active.count < Self.limit, let title = query.sessionTitle(button, in: sidebar),
                !active.contains(where: { $0.session.title == title })
            else { continue }
            active.append(Destination(button: button, session: .init(title: title, isWorking: true)))
        }
        guard query.ready else { return [] }
        targets = Array((active + recent.filter { !$0.session.isWorking }).prefix(Self.limit))
        return targets.map(\.session)
    }

    func open(_ index: Int) -> Bool {
        guard targets.indices.contains(index), AXIsProcessTrusted(), !Task.isCancelled else { return false }
        let target = targets[index]
        let query = SidebarQuery(pid: pid)
        // A recycled button, a different account or a closed chat must never
        // trigger a new search by name, or an action on a different row.
        guard let sidebar = query.navigation(),
            query.sessionTitle(target.button, in: sidebar) == target.session.title,
            query.prepare(target.button)
        else { return false }
        return AXUIElementPerformAction(target.button, kAXPressAction as CFString) == .success
    }
}

/// Bound both the AX messages and the overall lookup. Fail closed when the
/// desktop app changes its accessible structure or hides the sidebar.
private struct SidebarQuery {
    let pid: pid_t
    private let deadline = ContinuousClock.now + .milliseconds(250)
    var ready: Bool { !Task.isCancelled && ContinuousClock.now < deadline }

    func prepare(_ node: AXUIElement) -> Bool {
        let remaining = deadline - ContinuousClock.now
        guard !Task.isCancelled, remaining > .milliseconds(1) else { return false }
        AXUIElementSetMessagingTimeout(node, Float(min(.milliseconds(60), remaining) / .seconds(1)))
        return true
    }

    private func value(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
        guard prepare(node) else { return nil }
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success else { return nil }
        return result
    }

    func string(_ node: AXUIElement, _ key: String) -> String {
        value(node, key) as? String ?? ""
    }

    // Chromium may expose an explicit aria-label as AXDescription instead.
    func label(_ node: AXUIElement) -> String {
        let title = string(node, kAXTitleAttribute)
        return title.isEmpty ? string(node, kAXDescriptionAttribute) : title
    }

    private func element(_ node: AXUIElement, _ key: String) -> AXUIElement? {
        guard let item = value(node, key), CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        return (item as! AXUIElement)
    }

    func parent(_ node: AXUIElement) -> AXUIElement? { element(node, "AXParent") }

    func search(_ node: AXUIElement, _ key: String, limit: Int, text: String? = nil) -> [AXUIElement] {
        guard prepare(node) else { return [] }
        var parameters: [String: Any] = [
            "AXSearchKey": key, "AXDirection": "AXDirectionNext", "AXResultsLimit": limit,
        ]
        if let text { parameters["AXSearchText"] = text }
        var result: CFTypeRef?
        let status = AXUIElementCopyParameterizedAttributeValue(
            node, "AXUIElementsForSearchPredicate" as CFString, parameters as CFDictionary, &result)
        guard status == .success else { return [] }
        return result as? [AXUIElement] ?? []
    }

    /// Inactive Electron apps can omit both focus attributes. In that case
    /// follow only the first content child. Never collect a list of windows.
    private func sidebarHost() -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        if let host = element(app, kAXMainWindowAttribute) ?? element(app, kAXFocusedWindowAttribute) {
            return host
        }
        func child(at index: Int) -> AXUIElement? {
            guard prepare(app) else { return nil }
            var result: CFArray?
            guard
                AXUIElementCopyAttributeValues(app, kAXChildrenAttribute as CFString, index, 1, &result)
                    == .success
            else { return nil }
            return (result as? [AXUIElement])?.first
        }
        guard let first = child(at: 0) else { return nil }
        let host = string(first, kAXRoleAttribute) == kAXMenuBarRole ? child(at: 1) : first
        guard let host, string(host, kAXRoleAttribute) == kAXWindowRole else { return nil }
        return host
    }

    func navigation() -> AXUIElement? {
        guard var root = sidebarHost() else { return nil }
        for _ in 0..<14 {
            if string(root, "AXRole") == "AXWebArea" { break }
            guard let child = (value(root, "AXChildren") as? [AXUIElement])?.first else { return nil }
            root = child
        }
        guard string(root, "AXRole") == "AXWebArea", (value(root, "AXURL") as? URL)?.scheme == "app"
        else { return nil }
        for landmark in search(root, "AXLandmarkSearchKey", limit: 6) {
            guard string(landmark, "AXSubrole") == "AXLandmarkNavigation" else { continue }
            var node = landmark
            for _ in 0..<5 {
                if string(node, "AXDOMIdentifier") == "app-shell-sidebar" { return landmark }
                guard let p = parent(node) else { break }
                node = p
            }
        }
        return nil
    }

    // A Chromium search starting at a node can continue past its subtree.
    func contains(_ element: AXUIElement, in ancestor: AXUIElement) -> Bool {
        var node = element
        for _ in 0..<24 {
            guard let p = parent(node) else { return false }
            if p == ancestor { return true }
            node = p
        }
        return false
    }

    func sessionTitle(_ button: AXUIElement, in container: AXUIElement) -> String? {
        var owner: pid_t = 0
        guard ready, AXUIElementGetPid(button, &owner) == .success, owner == pid,
            (value(button, "AXDOMClassList") as? [String])?.contains("sidebar-item") == true,
            contains(button, in: container),
            string(button, "AXRole") == kAXButtonRole, value(button, "AXEnabled") as? Bool == true,
            let children = value(button, "AXChildren") as? [AXUIElement],
            children.contains(where: { string($0, "AXSubrole") == "AXApplicationGroup" })
        else { return nil }
        let title = label(button)
        return title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : title
    }
}
