import AppKit
import OrbitCore
import OrbitKit

@MainActor
final class ApplicationList: NSObject {
    struct Entry {
        let app: NSRunningApplication
        let item: OrbitItem
    }

    struct Snapshot {
        let entries: [Entry]
        var session: SwitchSession
        var target: Entry { entries[session.selected] }
        var items: [OrbitItem] { entries.map(\.item) }
    }

    var terminated: ((pid_t) -> Void)?
    var activated: ((pid_t) -> Void)?
    var switchOrder: SwitchOrder = .standard {
        didSet {
            if switchOrder != .smart { history.forgetPairs() }
        }
    }
    private let workspace = NSWorkspace.shared
    private let ownPid = ProcessInfo.processInfo.processIdentifier
    private var history = AppHistory()
    private var cache: [pid_t: Entry] = [:]
    private var lastInstance = [String: NSRunningApplication]()
    private var initialOrder = [pid_t: Int]()

    func start() {
        let center = workspace.notificationCenter
        center.addObserver(
            self, selector: #selector(activation(_:)), name: NSWorkspace.didActivateApplicationNotification,
            object: nil)
        center.addObserver(
            self, selector: #selector(exit(_:)), name: NSWorkspace.didTerminateApplicationNotification,
            object: nil)
        center.addObserver(
            self, selector: #selector(launch(_:)), name: NSWorkspace.didLaunchApplicationNotification,
            object: nil)

        // Bootstrap only process ordering. Never request a screen image or look at window names.
        if let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID) as? [[String: Any]]
        {
            for info in windows where info[kCGWindowLayer as String] as? Int == 0 {
                guard let p = info[kCGWindowOwnerPID as String] as? NSNumber else { continue }
                let pid = p.int32Value
                if initialOrder[pid] == nil { initialOrder[pid] = initialOrder.count }
            }
        }
        _ = collect()
        initialOrder.removeAll()
    }

    private func key(_ app: NSRunningApplication) -> String {
        app.bundleIdentifier ?? app.bundleURL?.standardizedFileURL.path ?? "pid:\(app.processIdentifier)"
    }

    private func eligible(_ app: NSRunningApplication) -> Bool {
        #if ORBIT_ROSTER_TEST
            // A separate integration build can count real test apps without
            // closing the user's apps or switching into their windows.
            guard app.bundleIdentifier?.hasPrefix("studio.z08.zorbit.test.") == true else { return false }
        #endif
        return app.activationPolicy == .regular && app.processIdentifier > 0
            && app.processIdentifier != ownPid && !app.isTerminated
            && app.bundleIdentifier != Bundle.main.bundleIdentifier
    }

    private func app(in note: Notification) -> NSRunningApplication? {
        note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    }

    @objc private func activation(_ note: Notification) {
        guard let app = app(in: note), eligible(app) else { return }
        remember(app)
        activated?(app.processIdentifier)
    }

    @discardableResult
    private func remember(_ app: NSRunningApplication) -> String {
        let id = key(app)
        lastInstance[id] = app
        history.activated(id, learning: switchOrder == .smart)
        return id
    }

    @objc private func exit(_ note: Notification) {
        guard let app = app(in: note) else { return }
        let pid = app.processIdentifier
        let id = cache.removeValue(forKey: pid)?.item.id ?? key(app)
        if lastInstance[id]?.isEqual(app) == true { lastInstance.removeValue(forKey: id) }
        terminated?(pid)
    }

    @objc private func launch(_ note: Notification) {
        guard let app = app(in: note), eligible(app) else { return }
        _ = entry(app)
    }

    private func entry(_ app: NSRunningApplication) -> Entry {
        let pid = app.processIdentifier
        if let cached = cache[pid], cached.app.isEqual(app), !cached.app.isTerminated { return cached }
        let name = app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? key(app)
        let icon =
            app.icon ?? app.bundleURL.map { workspace.icon(forFile: $0.resolvingSymlinksInPath().path) }
            ?? NSImage(named: NSImage.applicationIconName) ?? NSImage(size: NSSize(width: 64, height: 64))
        let result = Entry(app: app, item: OrbitItem(id: key(app), name: name, icon: icon))
        cache[pid] = result
        return result
    }

    private func collect(shortEdge: CGFloat? = nil) -> ([String: Entry], String?) {
        let front = workspace.frontmostApplication.flatMap { eligible($0) ? $0 : nil }
        let current = front.map(remember)
        var live = workspace.runningApplications.filter(eligible)
        if !initialOrder.isEmpty {
            live.sort {
                let l = initialOrder[$0.processIdentifier] ?? Int.max
                let r = initialOrder[$1.processIdentifier] ?? Int.max
                return l == r ? $0.processIdentifier > $1.processIdentifier : l < r
            }
        }
        var entries = [String: Entry]()
        var ranked = [String]()
        if let front { live.insert(front, at: 0) }
        for app in live {
            let id = key(app)
            if entries[id] == nil {
                ranked.append(id)
            } else if lastInstance[id]?.isEqual(app) != true {
                continue
            }
            // One slot per app. If several instances share its bundle ID,
            // return to the last one actually used, keeping the slot unchanged.
            entries[id] = entry(app)
        }
        history.reconcile(ranked, shortEdge: shortEdge)
        return (entries, current)
    }

    func snapshot(
        on screen: NSScreen, at time: TimeInterval, reverse: Bool, preview: Bool,
        allowSingleApp: Bool = false
    ) -> Snapshot? {
        let frame = screen.visibleFrame
        let shortEdge = min(frame.width, frame.height)
        let (byID, current) = collect(shortEdge: shortEdge)
        // While Settings owns the foreground, preview the dial as seen from
        // the last real app. This never counts as a switch for learning.
        let origin = current ?? (preview ? history.recent.first : nil)
        guard
            let session = SwitchSession(
                history: history, current: origin,
                shortEdge: shortEdge, now: time,
                backwards: reverse, preview: preview, order: switchOrder, allowSingleApp: allowSingleApp)
        else { return nil }
        // Draw, hit-test, and activate against exactly the same frozen order.
        guard let entries = session.entries(from: byID) else { return nil }
        return Snapshot(entries: entries, session: session)
    }

    /// Only the explicit window picker needs all instances behind an app slot.
    /// Keep the normal activation target first, even if the workspace lists it last.
    func instances(of target: Entry) -> [Entry] {
        var instances = [target]
        for app in workspace.runningApplications
        where app.processIdentifier != target.app.processIdentifier && eligible(app)
            && key(app) == target.item.id
        {
            instances.append(entry(app))
        }
        return instances
    }

    @discardableResult
    func bringForward(_ target: Entry) -> Bool {
        guard eligible(target.app) else { return false }
        if target.app.isActive { return true }
        if target.app.isHidden { target.app.unhide() }
        if NSApp.isActive { NSApp.yieldActivation(to: target.app) }
        return target.app.activate(options: [])
    }
}
