import Foundation

public enum Shortcut: String, CaseIterable, Sendable {
    case optionTab, optionSpace, controlOptionTab, commandTab

    public var label: String {
        switch self {
        case .optionTab: "⌥ Tab"
        case .optionSpace: "⌥ Space"
        case .controlOptionTab: "⌃ ⌥ Tab"
        case .commandTab: "⌘ Tab"
        }
    }
    public var modifierLabel: String {
        switch self {
        case .optionTab, .optionSpace: "⌥"
        case .commandTab: "⌘"
        case .controlOptionTab: "⌃ ⌥"
        }
    }
    public var keyLabel: String { self == .optionSpace ? "Space" : "Tab" }

    /// Resolve a missing or revoked privileged mode to the baseline shortcut.
    public func alternatives() -> [Shortcut] {
        [self] + [.optionTab, .controlOptionTab, .optionSpace].filter { $0 != self }
    }
}

/// The command override handles two named keys only. Matched releases follow
/// their press even when Command is lifted first. No typed text enters this model.
public struct OverrideGesture: Sendable {
    public enum Key: Hashable, Sendable { case tab, escape }
    public enum Outcome: Equatable, Sendable { case pass, consume, choose(backwards: Bool), cancel }

    private var pending = Set<Key>()
    public init() {}

    public mutating func route(
        _ key: Key, down: Bool, command: Bool, shift: Bool,
        otherModifiers: Bool, switching: Bool
    ) -> Outcome {
        if !down { return pending.remove(key) == nil ? .pass : .consume }
        if otherModifiers {
            pending.remove(key)
            return .pass
        }
        switch key {
        case .tab where command:
            pending.insert(key)
            return .choose(backwards: shift)
        case .escape where switching:
            pending.insert(key)
            return .cancel
        default:
            pending.remove(key)
            return .pass
        }
    }
}
