import ApplicationServices
import Foundation
import OrbitCore

/// One short-lived Accessibility snapshot per highlighted app. All synchronous
/// IPC stays off the UI thread and the global shortcut callback. Handles never
/// leave this actor or get looked up by a potentially duplicated window title.
actor ApplicationWindows {
    private typealias Target = (pid: pid_t, window: AXUIElement)
    private static let lookupBudget = Duration.milliseconds(250)
    private let pids: [pid_t]
    private var targets = [Target]()

    init(pids: [pid_t]) { self.pids = pids }

    private func windows(in pid: pid_t) -> [AXUIElement]? {
        guard pid > 0, pid != getpid(), !Task.isCancelled, AXIsProcessTrusted() else { return nil }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.10)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &value) == .success
        else { return nil }
        return value as? [AXUIElement]
    }

    func discover() -> WindowPicker? {
        // Bound total work as well as each AX message, including apps with many
        // processes. A slow desktop must not leave a queued confirmation hanging.
        let deadline = ContinuousClock.now + Self.lookupBudget
        var all = [Target]()
        for pid in pids {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
            if let found = windows(in: pid) { all += found.map { (pid, $0) } }
        }
        guard targets.isEmpty, all.count > 1 else { return nil }
        var regular = [Target]()
        var minimized = [Target]()
        var seen = Set<AXUIElement>()
        let attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXMainAttribute, kAXMinimizedAttribute]
        for target in all where seen.insert(target.window).inserted {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
            let (pid, window) = target
            var owner: pid_t = 0
            guard AXUIElementGetPid(window, &owner) == .success, owner == pid else { continue }
            AXUIElementSetMessagingTimeout(window, 0.08)
            var result: CFArray?
            let status = AXUIElementCopyMultipleAttributeValues(window, attributes as CFArray, [], &result)
            if status == .cannotComplete { return nil }
            guard status == .success, let values = result as? [Any], values.count == attributes.count,
                values[0] as? String == kAXWindowRole
            else { continue }
            // Some toolkit windows omit the subrole. Exclude dialogs, floating
            // palettes and other known non-document windows.
            if let role = values[1] as? String, role != kAXStandardWindowSubrole && role != kAXUnknownSubrole
            {
                continue
            }
            if values[3] as? Bool == true {
                minimized.append(target)
            } else if pid == pids.first && values[2] as? Bool == true {
                regular.insert(target, at: 0)
            } else {
                regular.append(target)
            }
        }
        guard regular.count + minimized.count > 1 else { return nil }
        targets = regular + minimized
        return WindowPicker(
            minimized: Array(repeating: false, count: regular.count)
                + Array(repeating: true, count: minimized.count))
    }

    /// Only requested when the user opens the list. Preserve each slot even
    /// if an app omits a title or a window has closed since discovery.
    func titles() -> [String] {
        var names = Array(repeating: "", count: targets.count)
        guard AXIsProcessTrusted() else { return names }
        let deadline = ContinuousClock.now + Self.lookupBudget
        for (index, target) in targets.enumerated() {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { break }
            var value: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(target.window, kAXTitleAttribute as CFString, &value)
            if status == .cannotComplete { break }
            if status == .success { names[index] = value as? String ?? "" }
        }
        return names
    }

    func owner(at index: Int) -> pid_t? {
        targets.indices.contains(index) ? targets[index].pid : nil
    }

    func raise(_ index: Int) -> Bool {
        guard let pid = owner(at: index), let live = windows(in: pid) else { return false }
        let target = targets[index].window
        guard live.contains(target), !Task.isCancelled else { return false }
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(target, kAXMinimizedAttribute as CFString, &value) == .success,
            value as? Bool == true
        {
            guard !Task.isCancelled,
                AXUIElementSetAttributeValue(target, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                    == .success
            else { return false }
        }
        guard !Task.isCancelled else { return false }
        let main = AXUIElementSetAttributeValue(target, kAXMainAttribute as CFString, kCFBooleanTrue)
        guard !Task.isCancelled else { return false }
        let raised = AXUIElementPerformAction(target, kAXRaiseAction as CFString)
        return raised == .success || (main == .success && raised == .actionUnsupported)
    }
}
