import ApplicationServices
import Foundation
import OrbitCore

/// Chrome can stop advertising a window after a Space change. Keep only
/// its last validated handles briefly, never titles or background observers.
@MainActor
final class WindowSources {
    private var chrome: ApplicationWindows?
    private var expiry: Task<Void, Never>?
    private let lifetime: Duration

    init(lifetime: Duration = .seconds(300)) { self.lifetime = lifetime }

    func source(for bundle: String?, pids: [pid_t]) -> ApplicationWindows? {
        guard !pids.isEmpty else { return nil }
        guard bundle == "com.google.Chrome" else { return ApplicationWindows(pids: pids) }
        if chrome?.pids != pids {
            chrome = ApplicationWindows(pids: pids, offscreenFrames: ApplicationWindows.offscreenWindowFrames)
        }
        expiry?.cancel()
        expiry = Task { [weak self, lifetime] in
            try? await Task.sleep(for: lifetime)
            if !Task.isCancelled { self?.clear() }
        }
        return chrome
    }

    func clear(pid: pid_t? = nil) {
        if let pid, chrome?.pids.contains(pid) != true { return }
        expiry?.cancel()
        expiry = nil
        chrome = nil
    }
}

/// All synchronous IPC stays off the UI thread and the global shortcut callback.
/// Handles never leave this actor or get looked up by a potentially duplicated title.
actor ApplicationWindows {
    private typealias Target = (pid: pid_t, window: AXUIElement)
    private static let lookupBudget = Duration.milliseconds(250)
    // A Space transition can stall Chrome beyond the first two reads.
    // Give discovery one extra attempt, without extending titles or activation.
    private static let discoveryBudget = Duration.milliseconds(350)
    nonisolated let pids: [pid_t]
    typealias OffscreenFrames = @Sendable (pid_t) -> [CGRect]
    private let offscreenFrames: OffscreenFrames?
    private var targets = [Target]()
    private(set) var didTimeOut = false

    init(pids: [pid_t], offscreenFrames: OffscreenFrames? = nil) {
        self.pids = pids
        self.offscreenFrames = offscreenFrames
    }

    /// Busy apps can miss the first AX request while switching Spaces or
    /// creating a window. Retry reads only, within the caller's shared budget.
    private func read(
        _ element: AXUIElement, until deadline: ContinuousClock.Instant, _ operation: () -> AXError
    ) -> AXError {
        for limit in [Duration.milliseconds(100), .milliseconds(140), .milliseconds(100)] {
            let remaining = deadline - ContinuousClock.now
            guard !Task.isCancelled, remaining > .milliseconds(1) else { break }
            AXUIElementSetMessagingTimeout(element, Float(min(limit, remaining) / .seconds(1)))
            let status = operation()
            if status != .cannotComplete { return status }
        }
        didTimeOut = true
        return .cannotComplete
    }

    private func windows(in pid: pid_t, until deadline: ContinuousClock.Instant) -> [AXUIElement]? {
        guard pid > 0, pid != getpid(), !Task.isCancelled, AXIsProcessTrusted() else { return nil }
        let application = AXUIElementCreateApplication(pid)
        // Chrome can omit its main window from AXWindows when that window is
        // on another Space. Ask for all three in one round trip, including on
        // confirmation, so an off-Space selection is not rejected as closed.
        let attributes = [kAXWindowsAttribute, kAXMainWindowAttribute, kAXFocusedWindowAttribute]
        var result: CFArray?
        let status = read(application, until: deadline) {
            AXUIElementCopyMultipleAttributeValues(application, attributes as CFArray, [], &result)
        }
        guard status != .cannotComplete else { return nil }
        let values = (status == .success ? result as? [AnyObject] : nil) ?? []
        var listed = values.first as? [AXUIElement]
        // Some applications support only the individual attribute request.
        if listed == nil {
            var value: CFTypeRef?
            let single = read(application, until: deadline) {
                AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &value)
            }
            if single == .success { listed = value as? [AXUIElement] }
        }
        var found = listed ?? []
        // Unsupported attributes arrive as AXValue errors, not windows.
        for value in values.dropFirst() where CFGetTypeID(value) == AXUIElementGetTypeID() {
            let window = value as! AXUIElement
            if !found.contains(window) { found.append(window) }
        }
        return listed != nil || !found.isEmpty ? found : nil
    }

    private struct WindowState {
        let main: Bool
        let minimized: Bool
    }

    /// Query each handle once. A previously seen window must also match an
    /// offscreen frame owned by this process. A frame alone is never a target.
    private func state(
        of target: Target, matching frames: [CGRect]? = nil, until deadline: ContinuousClock.Instant
    ) -> WindowState? {
        let window = target.window
        var owner: pid_t = 0
        guard AXUIElementGetPid(window, &owner) == .success, owner == target.pid else { return nil }
        var keys = [kAXRoleAttribute, kAXSubroleAttribute, kAXMainAttribute, kAXMinimizedAttribute]
        if frames != nil { keys += [kAXPositionAttribute, kAXSizeAttribute] }
        var result: CFArray?
        let status = read(window, until: deadline) {
            AXUIElementCopyMultipleAttributeValues(window, keys as CFArray, [], &result)
        }
        guard status == .success, let values = result as? [AnyObject], values.count == keys.count,
            values[0] as? String == kAXWindowRole
        else { return nil }
        let role = values[1] as? String
        if let frames {
            guard role == kAXStandardWindowSubrole,
                let frame = Self.frame(position: values[4], size: values[5]), frames.contains(frame)
            else { return nil }
        } else if let role, role != kAXStandardWindowSubrole && role != kAXUnknownSubrole {
            // Toolkit windows may omit the subrole. Exclude known dialogs and palettes.
            return nil
        }
        return WindowState(main: values[2] as? Bool == true, minimized: values[3] as? Bool == true)
    }

    private static func frame(position: AnyObject, size: AnyObject) -> CGRect? {
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
            AXValueGetValue(position as! AXValue, .cgPoint, &origin),
            AXValueGetValue(size as! AXValue, .cgSize, &dimensions)
        else { return nil }
        return CGRect(origin: origin, size: dimensions)
    }

    static func offscreenWindowFrames(for pid: pid_t) -> [CGRect] {
        let info = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
        guard let records = info as? [[String: Any]] else { return [] }
        return records.compactMap { record in
            guard record[kCGWindowOwnerPID as String] as? pid_t == pid,
                record[kCGWindowLayer as String] as? Int == 0,
                record[kCGWindowIsOnscreen as String] as? Bool != true,
                let bounds = record[kCGWindowBounds as String] as? [String: Any],
                let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), !frame.isEmpty
            else { return nil }
            return frame
        }
    }

    /// Give Chrome one fresh snapshot after a long stall, only while the
    /// dial is still browsing that app. A confirmed choice never starts a retry.
    func discoverForDial(retryWhile browsing: @MainActor @Sendable () -> Bool) async -> WindowPicker? {
        let result = discover()
        guard result == nil, didTimeOut, offscreenFrames != nil, !Task.isCancelled,
            await browsing(), !Task.isCancelled
        else { return result }
        return discover()
    }

    func discover() -> WindowPicker? {
        // Bound total work as well as each AX message, including apps with many
        // processes. A slow desktop must not leave a queued confirmation hanging.
        guard !Task.isCancelled else { return nil }
        didTimeOut = false
        let deadline = ContinuousClock.now + Self.discoveryBudget
        defer { if ContinuousClock.now >= deadline { didTimeOut = true } }
        var live = [Target]()
        var seen = Set<AXUIElement>()
        var missing = [(pid: pid_t, previous: [Target])]()
        for pid in pids {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
            guard let found = windows(in: pid, until: deadline) else { continue }
            for window in found where seen.insert(window).inserted { live.append((pid, window)) }
            if offscreenFrames != nil {
                let previous = targets.filter { $0.pid == pid && !seen.contains($0.window) }
                if !previous.isEmpty { missing.append((pid, previous)) }
            }
        }
        guard live.count > 1 || offscreenFrames != nil else { return nil }
        var regular = [Target]()
        var minimized = [Target]()
        func collect(_ target: Target, matching frames: [CGRect]? = nil) {
            guard let state = state(of: target, matching: frames, until: deadline) else { return }
            if state.minimized {
                minimized.append(target)
            } else if target.pid == pids.first && state.main {
                regular.insert(target, at: 0)
            } else {
                regular.append(target)
            }
        }
        for target in live {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
            collect(target)
        }
        guard !didTimeOut else { return nil }

        // Recovery is best effort. A slow, stale reference must never discard
        // the windows Chrome just returned. Preserve process order across Spaces.
        if let offscreenFrames {
            for (pid, previous) in missing {
                guard !Task.isCancelled, ContinuousClock.now < deadline else { break }
                let frames = offscreenFrames(pid)
                guard !frames.isEmpty else { continue }
                for target in previous {
                    guard !Task.isCancelled, ContinuousClock.now < deadline else { break }
                    collect(target, matching: frames)
                }
            }
        }
        guard !Task.isCancelled else { return nil }
        if regular.count + minimized.count < 2 && (didTimeOut || ContinuousClock.now >= deadline) {
            // Retain the last good snapshot for the single retry while browsing.
            return nil
        }
        targets = regular + minimized
        guard targets.count > 1 else { return nil }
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
            let status = read(target.window, until: deadline) {
                AXUIElementCopyAttributeValue(target.window, kAXTitleAttribute as CFString, &value)
            }
            if status == .cannotComplete { break }
            if status == .success { names[index] = value as? String ?? "" }
        }
        return names
    }

    func owner(at index: Int) -> pid_t? {
        targets.indices.contains(index) ? targets[index].pid : nil
    }

    func raise(_ index: Int) -> Bool {
        let deadline = ContinuousClock.now + Self.lookupBudget
        guard let pid = owner(at: index), let live = windows(in: pid, until: deadline),
            !Task.isCancelled
        else { return false }
        let target = targets[index].window
        if !live.contains(target) {
            // Recheck only the chosen handle, never the rest of the prior snapshot.
            guard let frames = offscreenFrames?(pid), !frames.isEmpty,
                state(of: targets[index], matching: frames, until: deadline) != nil,
                !Task.isCancelled
            else { return false }
        }
        AXUIElementSetMessagingTimeout(target, 0.08)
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
