import Foundation

/// A stable seed across launches, hardware architectures and Swift hash versions.
public struct Variation: Sendable {
    private var state: UInt64

    public init(_ key: String) {
        state = key.utf8.reduce(14695981039346656037) { ($0 ^ UInt64($1)) &* 1099511628211 }
    }

    public mutating func unit() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var r = state
        r = (r ^ (r >> 30)) &* 0xBF58476D1CE4E5B9
        r = (r ^ (r >> 27)) &* 0x94D049BB133111EB
        return Double((r ^ (r >> 31)) >> 11) / 9_007_199_254_740_992
    }

    public mutating func between(_ lower: Double, _ upper: Double) -> Double {
        lower + (upper - lower) * unit()
    }
}

public struct Ink: Hashable, Sendable {
    public let r, g, b: Double
    public init(_ hex: Int) {
        self.init(
            Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255,
            Double(hex & 255) / 255)
    }
    public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    public func mix(_ other: Ink, _ t: Double) -> Ink {
        Ink(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }
}

public struct Light: Hashable, Sendable {
    public let zenith, horizon, sun, distant, near, foil: Ink
    public let elevation: Double

    private init(
        _ zenith: Int, _ horizon: Int, _ sun: Int, _ distant: Int, _ near: Int,
        _ foil: Int, _ elevation: Double
    ) {
        self.zenith = Ink(zenith); self.horizon = Ink(horizon); self.sun = Ink(sun)
        self.distant = Ink(distant); self.near = Ink(near); self.foil = Ink(foil)
        self.elevation = elevation
    }
    private init(_ a: Light, _ b: Light, _ t: Double) {
        zenith = a.zenith.mix(b.zenith, t)
        horizon = a.horizon.mix(b.horizon, t)
        sun = a.sun.mix(b.sun, t)
        distant = a.distant.mix(b.distant, t)
        near = a.near.mix(b.near, t)
        foil = a.foil.mix(b.foil, t)
        elevation = a.elevation + (b.elevation - a.elevation) * t
    }

    // The sun follows an imagined day. No location or astronomy data is used.
    private static let blue = Light(0x0c1427, 0x384f75, 0xb4cce7, 0x1d304e, 0x0d172b, 0xb8d4fb, 0.33)
    private static let timeline: [(Int, Light)] = [
        (0, blue),
        (290, Light(0x131b3d, 0x987692, 0xcdbbea, 0x383558, 0x131c37, 0xf3cae8, 0.58)),
        (409, Light(0x435b83, 0xffca99, 0xff8959, 0x746474, 0x243559, 0xffdaa7, 0.48)),
        (555, Light(0x476c8c, 0xfde4c1, 0xf4b853, 0x5d8387, 0x13374b, 0xffedc0, 0.38)),
        (760, Light(0x397993, 0xbae1de, 0xffe1a3, 0x357984, 0x11384c, 0xe3fff4, 0.30)),
        (970, Light(0x235169, 0xfac88e, 0xf89e3e, 0x826464, 0x24354a, 0xffdfaa, 0.40)),
        (1120, Light(0x12263c, 0xe6ac7b, 0xe75c2f, 0x35435b, 0x102336, 0xffcd92, 0.525)),
        (1220, Light(0x111936, 0x896180, 0xec8977, 0x423855, 0x101d32, 0xffbeaa, 0.51)),
        (1335, Light(0x101a34, 0x4b5381, 0xc2d3f4, 0x2b345c, 0x11192f, 0xffdeca, 0.38)),
        (1440, blue),
    ]

    public static func at(_ minutes: Int) -> Light {
        let stamp = wrapped(minutes, by: 1440)
        for i in 1..<timeline.count where stamp < timeline[i].0 {
            let (t0, a) = timeline[i - 1], (t1, b) = timeline[i]
            let t = Double(stamp - t0) / Double(t1 - t0)
            return Light(a, b, t * t * (3 - 2 * t))
        }
        return blue
    }
}

public struct Edition: Hashable, Sendable {
    public let day: Int
    public let minute: Int
    public enum Composition: Int, Sendable { case ridge, inlet, eclipse }
    public var composition: Composition {
        // Adjacent days use visibly different silhouettes, within one visual language.
        Composition(rawValue: wrapped((day % 100), by: 3)) ?? .ridge
    }
    public var light: Light { .at(minute) }
    public var seed: Variation { Variation("orbit-print-\(day)") }

    public init(day: Int, minute: Int) {
        self.day = day
        self.minute = wrapped(minute, by: 1440)
    }

    public init(date: Date = Date(), timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        day = (parts.year ?? 0) * 10_000 + (parts.month ?? 1) * 100 + (parts.day ?? 1)
        minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
