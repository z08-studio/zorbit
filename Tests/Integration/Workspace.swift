import AppKit
import OrbitCore

// In this isolated build only, redirect workspace notifications and app handles
// to an in-process workspace. No UI events, foreground apps or windows are used.
typealias NSRunningApplication = TestApplication
typealias NSWorkspace = TestWorkspace
typealias NSScreen = TestScreen

struct TestScreen {
    let visibleFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
}

@MainActor
final class TestApplication: NSObject {
    var bundleIdentifier: String?
    let bundleURL: URL? = nil
    let processIdentifier: pid_t
    var localizedName: String?
    var activationPolicy: NSApplication.ActivationPolicy = .regular
    var icon: NSImage? = NSImage(systemSymbolName: "square.fill", accessibilityDescription: nil)
    var isActive: Bool { NSWorkspace.shared.frontmostApplication === self }
    var isTerminated = false
    var isHidden = false
    init(_ name: String, _ id: pid_t) {
        localizedName = name
        processIdentifier = id
        bundleIdentifier = "studio.z08.zorbit.test." + name
    }
    func unhide() { isHidden = false }
    func activate(options: AppKit.NSApplication.ActivationOptions) -> Bool {
        precondition(!isTerminated)
        NSWorkspace.shared.visit(self)
        return true
    }
}

@MainActor
final class TestWorkspace {
    static let shared = NSWorkspace()
    static let didActivateApplicationNotification = Notification.Name("MockActivated")
    static let didTerminateApplicationNotification = Notification.Name("MockExits")
    static let didLaunchApplicationNotification = Notification.Name("MockLaunch")
    static let applicationUserInfoKey = "test-app"
    var frontmostApplication: NSRunningApplication?
    var runningApplications: [NSRunningApplication] = []
    let notificationCenter = NotificationCenter()
    func icon(forFile path: String) -> NSImage { NSImage(size: .init(width: 64, height: 64)) }
    func visit(_ app: NSRunningApplication) {
        frontmostApplication = app
        notificationCenter.post(
            name: Self.didActivateApplicationNotification, object: self,
            userInfo: [Self.applicationUserInfoKey: app])
    }
    func remove(_ app: NSRunningApplication) {
        app.isTerminated = true
        notificationCenter.post(
            name: Self.didTerminateApplicationNotification, object: self,
            userInfo: [Self.applicationUserInfoKey: app])
    }
}

extension NSApplication {
    func yieldActivation(to: NSRunningApplication) {}
}

// Match the system function's spelling so no real window metadata is read.
// swift-format-ignore: AlwaysUseLowerCamelCase
@MainActor
let CGWindowListCopyWindowInfo: (CGWindowListOption, CGWindowID) -> CFArray? = { _, _ in nil }

@main @MainActor struct WorkspaceCheck {
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let screen = NSScreen()
        let w = NSWorkspace.shared
        let dune = NSRunningApplication("Dune", 2_000_001)
        let tide = NSRunningApplication("Tide", 2_000_002)
        let pine = NSRunningApplication("Pine", 2_000_003)
        let ember = NSRunningApplication("Ember", 2_000_004)
        let ignored = NSRunningApplication("Helper", 2_000_005)
        ignored.activationPolicy = .accessory
        let extra = NSRunningApplication("Dune", 2_000_006)
        w.runningApplications = [pine, tide, ember, extra, ignored, dune]
        w.frontmostApplication = dune
        let list = ApplicationList()
        list.start()
        func get(_ preview: Bool = false) -> ApplicationList.Snapshot {
            list.snapshot(on: screen, at: 0, reverse: false, preview: preview)!
        }
        func path() {
            for app in [dune, tide, pine, ember, dune, tide, pine, ember, dune] {
                w.visit(app)
                w.visit(app)
            }
        }
        path()
        var s = get()
        precondition(s.items.map(\.name) == ["Dune", "Ember", "Tide", "Pine"])
        precondition(s.target.app === ember)
        precondition(s.entries.first?.app === dune)
        s.session.step(1)
        precondition(s.target.app === tide)
        precondition(s.items[s.session.selected].id == s.session.key)
        w.frontmostApplication = nil
        precondition(get(true).items.map(\.name) == ["Dune", "Ember", "Tide", "Pine"])
        w.frontmostApplication = dune
        list.switchOrder = .recent
        precondition(get().items.map(\.name) == ["Dune", "Ember", "Pine", "Tide"])
        precondition(s.target.app === tide)
        list.switchOrder = .smart
        precondition(get().items.map(\.name) == ["Dune", "Ember", "Pine", "Tide"])
        path()
        var held = get()
        held.session.step(1)
        tide.isHidden = true
        precondition(list.bringForward(held.target))
        precondition(w.frontmostApplication === tide && !tide.isHidden)
        precondition(get().target.app === dune)
        precondition(list.bringForward(get().target))
        precondition(w.frontmostApplication === dune)
        // A different process of the same app gains focus. It should inherit the slot
        // even when it is last in the system list, then fall back on the next opening.
        w.runningApplications.reverse()
        w.visit(extra)
        w.visit(ember)
        let other = get()
        precondition(other.target.app === extra)
        precondition(list.instances(of: other.target).map(\.app) == [extra, dune])
        w.remove(extra)
        precondition(!list.bringForward(other.target))
        precondition(get().target.app === dune)
        precondition(list.instances(of: get().target).map(\.app) == [dune])
        list.switchOrder = .fixed
        let stable = get().items.map(\.name)
        w.visit(pine)
        precondition(get().items.map(\.name) == stable)
        w.remove(tide)
        precondition(!list.bringForward(held.target))
        precondition(get().items.count == 3)
        precondition(!get().items.contains(where: { $0.name == "Tide" }))
        print(
            "ApplicationList passed with a simulated workspace, three order modes and two instances of one app."
        )
    }
}
