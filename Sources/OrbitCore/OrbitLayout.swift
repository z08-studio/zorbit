import CoreGraphics
import Foundation

/// All dial coordinates start at the top and increase clockwise in a flipped view.
public struct OrbitLayout: Equatable, Sendable {
    public let count: Int
    public let diameter: CGFloat
    public let capacity: Int
    public let pages: [Range<Int>]
    public let iconSize: CGFloat
    public let rimWidth: CGFloat

    public var radius: CGFloat { diameter / 2 }
    public var orbit: CGFloat { radius - rimWidth / 2 }
    public var core: CGFloat { radius - rimWidth }
    public var center: CGPoint { CGPoint(x: radius, y: radius) }
    public var deadZone: CGFloat { max(20, core * 0.36) }
    public var pageCount: Int { pages.count }

    private static func limit(for shortEdge: CGFloat) -> CGFloat {
        min(520, max(1, floor(shortEdge * 0.65)))
    }

    public func dialFrame(in area: CGRect) -> CGRect {
        CGRect(
            x: round(area.midX - radius), y: round(area.midY - radius),
            width: diameter, height: diameter)
    }

    /// Preserve a held dial through Dock relayouts without moving its hit areas.
    public func canStay(centeredIn original: CGRect, on available: CGRect) -> Bool {
        diameter <= Self.limit(for: min(available.width, available.height))
            && available.contains(dialFrame(in: original))
    }

    public init(count: Int, shortEdge: CGFloat) {
        precondition(count > 0)
        self.count = count
        let cap = Self.limit(for: shortEdge)
        // The annulus scales down only for tiny displays. Leave enough room for
        // the highlighted icon as well as a real gap to its neighbours.
        let scale = min(1, cap / 260)
        let pitch = 60 * scale
        let maxRim = 82 * scale
        let capacity = max(2, Int(.pi / asin(min(1, pitch / (cap - maxRim)))))
        self.capacity = capacity
        let pageCount = (count + capacity - 1) / capacity
        let base = count / pageCount
        let extra = count % pageCount
        self.pages = (0..<pageCount).map { page in
            let start = page * base + min(page, extra)
            return start..<(start + base + (page < extra ? 1 : 0))
        }
        let n = CGFloat(min(capacity, count))
        let preferred: CGFloat
        switch n {
        case ...6: preferred = 264 + n * 6
        case ...12: preferred = 300 + (n - 6) * (80 / 6)
        default: preferred = 380 + (n - 12) * (100 / 6)
        }
        let diameter = pageCount > 1 ? cap : min(cap, preferred.rounded())
        self.diameter = diameter
        let width = max(64 * scale, min(82 * scale, (diameter * 0.209).rounded()))
        rimWidth = width
        let most = base + (extra == 0 ? 0 : 1)
        let chord = (diameter - width) * sin(.pi / CGFloat(max(2, most)))
        iconSize = floor(min(width * 0.704, chord - 10 * scale, 54 * scale))
    }

    public func page(of index: Int) -> Int {
        precondition((0..<count).contains(index))
        // Larger pages are at the front. No last-page gap or singleton tail.
        let base = count / pageCount
        let extra = count % pageCount
        let split = extra * (base + 1)
        return index < split ? index / (base + 1) : extra + (index - split) / base
    }

    public func angle(of index: Int) -> CGFloat {
        let slots = pages[page(of: index)]
        return 2 * .pi * CGFloat(index - slots.lowerBound) / CGFloat(slots.count)
    }

    public func point(angle: CGFloat, distance: CGFloat) -> CGPoint {
        CGPoint(x: radius + distance * sin(angle), y: radius - distance * cos(angle))
    }

    public func position(of index: Int) -> CGPoint { point(angle: angle(of: index), distance: orbit) }

    /// Merge the pages clockwise. Pages differ by at most one slot, with the
    /// larger ones first, so each round is already in increasing angle order.
    var angularOrder: [Int] {
        var result = [Int]()
        result.reserveCapacity(count)
        for slot in 0..<pages[0].count {
            for page in pages where slot < page.count { result.append(page.lowerBound + slot) }
        }
        return result
    }

    public func turned(from index: Int, pages delta: Int) -> Int {
        let dst = pages[wrapped(page(of: index) + delta, by: pageCount)]
        let fraction = angle(of: index) / (2 * .pi)
        return dst.lowerBound + Int((fraction * CGFloat(dst.count)).rounded()) % dst.count
    }

    public func hit(_ point: CGPoint, page: Int, held: Int? = nil) -> Int? {
        guard pages.indices.contains(page) else { return nil }
        let dx = point.x - radius, dy = point.y - radius
        let distance = hypot(dx, dy)
        guard distance > deadZone, distance <= radius + 5 else { return nil }
        let slots = pages[page]
        let stride = 2 * CGFloat.pi / CGFloat(slots.count)
        let angle = atan2(dx, -dy)
        if let held, slots.contains(held) {
            let gap = (angle - self.angle(of: held)).remainder(dividingBy: 2 * .pi)
            if abs(gap) < stride / 2 + min(0.065, stride * 0.10) { return held }
        }
        return slots.lowerBound + wrapped(Int((angle / stride).rounded()), by: slots.count)
    }
}

func wrapped(_ value: Int, by modulus: Int) -> Int {
    let remainder = value % modulus
    return remainder < 0 ? remainder + modulus : remainder
}

public struct PointerIntent: Sendable {
    private var anchor: CGPoint
    public private(set) var held: Int?

    public init(at point: CGPoint) { anchor = point }

    public mutating func moved(_ point: CGPoint, in layout: OrbitLayout, page: Int) -> Int? {
        // Re-anchor after a keypress. A parked cursor must not steal the selection.
        guard held != nil || hypot(point.x - anchor.x, point.y - anchor.y) >= 4 else { return nil }
        let index = layout.hit(point, page: page, held: held)
        if index == nil { anchor = point }
        held = index
        return index
    }
}

public struct WheelIntent: Sendable {
    private var distance: CGFloat = 0
    private var latched = false
    private var last: TimeInterval = -.infinity
    public init() {}

    public mutating func push(
        delta: CGFloat, at time: TimeInterval, precise: Bool,
        began: Bool, momentum: Bool
    ) -> Int? {
        guard !momentum, delta != 0 else { return nil }
        if began || time - last > 0.24 {
            distance = 0
            latched = false
        }
        defer { last = time }
        if !precise { return delta > 0 ? 1 : -1 }
        if latched { return nil }
        if distance * delta < 0 { distance = 0 }
        distance += delta
        guard abs(distance) >= 24 else { return nil }
        latched = true
        return distance > 0 ? 1 : -1
    }
}
