import Foundation

public enum CenterArt: String, Sendable {
    case ink, paper, daylight

    public static let standard: CenterArt = .ink
}

/// Coordinates are fractions of the aperture diameter. The renderer and
/// the visibility check use the same creases, cut lines and projection.
package struct PaperShape: Sendable, Equatable {
    package struct Disc: Sendable, Equatable {
        package let x, y, radius: Double
    }

    package let backing, sun, moon: Disc
    package let hinge, projection, lift: Double
    package let movement: Double
    private let foldHeight, curvature: Double
    private let slopes, folds: SIMD4<Double>

    package static let opening = PaperShape(PaperMotion.opening)

    fileprivate init(_ p: SIMD16<Double>, movement: Double = 0) {
        self.movement = movement
        backing = Disc(x: 0.186 + 0.23 * p[3], y: 0.412 + 0.126 * p[15], radius: 0.58 - 0.085 * p[13])
        sun = Disc(x: 0.418 + 0.165 * p[0], y: 0.469 + 0.082 * p[1], radius: 0.343 + 0.092 * p[2])
        moon = Disc(x: sun.x + p[4], y: sun.y + p[5], radius: sun.radius * (0.837 + 0.143 * p[6]))
        hinge = 1.47 * p[7] + 0.58 * p[15]
        let bend = p[7] * p[7]
        let tilt = 0.1 + 1.96 * bend + 0.32 * abs(p[14]) + 0.8 * movement
        projection = cos(tilt)
        lift = sin(tilt)
        foldHeight = -moon.radius * (0.782 - 0.52 * bend - 0.216 * p[14] - 0.13 * movement)
        curvature = 0.64 + 0.57 * p[13]
        slopes = SIMD4(p[8], p[9], p[10], p[11])
        folds = SIMD4(p[12], p[13], p[14], p[15])
    }

    package func crease(_ x: Double) -> Double {
        foldHeight + curvature * (x + 0.048) * (x + 0.048)
    }

    /// Horizontal cuts, ordered back to front. The near sheet holds the caption.
    package func ridges(_ x: Double) -> SIMD4<Double> {
        let a = x - 0.5, l = x - 0.045 - 0.36 * slopes.z
        let z = x - 0.769 - 0.338 * folds.y, w = a + 0.198 * folds.w
        let tip = 0.42 * abs(slopes.z) + 0.11 * abs(folds.y)
        let rear = 0.605 + 0.105 * slopes.y + (-0.46 + 0.677 * slopes.x) * a + 0.42 * slopes.w * a * a
        let left = 0.585 + 0.098 * folds.x + (0.20 + 0.34 * slopes.z) * l + (0.13 + 0.44 * folds.z) * l * l
        let right =
            0.597 + 0.088 * folds.z + (0.51 + 0.38 * slopes.w) * z * z
            + tip * (sqrt(z * z + 0.0009) - 0.105)
        let front = 0.672 + 0.035 * folds.x + 0.44 * w * w + 0.142 * slopes.z * w
        return SIMD4(rear, left, right, front)
    }

    /// Count visible portions of each sheet on a sparse grid above the title.
    /// Reject a fold if the landscape would swallow the entire eclipse.
    func isLegible(grid: Double = 0.068, minimum: Double = 0.075) -> Bool {
        let c = cos(hinge), s = sin(hinge)
        var orange = 0, indigo = 0, sky = 0, total = 0
        for x in stride(from: 0.024, to: 1, by: grid) {
            let horizon = ridges(x).min()
            for y in stride(from: 0.028, to: 0.7, by: grid) {
                guard (x - 0.5) * (x - 0.5) + (y - 0.5) * (y - 0.5) < 0.245 else { continue }
                total += 1
                guard y < horizon else { continue }
                let dx = x - moon.x, dy = y - moon.y
                if dx * dx + dy * dy < moon.radius * moon.radius {
                    let u = c * dx - s * dy, v = s * dx + c * dy
                    let fold = crease(u), top = -sqrt(max(0, moon.radius * moon.radius - u * u))
                    if v >= fold - max(0, projection) * max(0, fold - top) {
                        indigo += 1
                        continue
                    }
                }
                let sx = x - sun.x, sy = y - sun.y
                if sx * sx + sy * sy < sun.radius * sun.radius { orange += 1 } else { sky += 1 }
            }
        }
        return Double(min(orange, indigo, sky)) >= minimum * Double(total)
    }
}

/// The sequence belongs to the dial, independent of app identity and direction.
/// Only a selection change or a new presentation advances it.
package struct PaperMotion: Sendable {
    private typealias Pose = SIMD16<Double>
    fileprivate static let opening = SIMD16<Double>(
        0, 0, 0, 0, -0.098, -0.076, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    private static let rates = Pose(16, 18, 17, 16, 21, 21, 20, 19, 23, 20, 23, 21, 25, 23, 26, 24)
    private var random: Variation
    private var recent = [Pose]()
    private var origin = opening
    private var velocity = Pose.zero
    private var target = opening
    private var start: TimeInterval?

    package init(seed: Variation = Variation(UUID().uuidString)) {
        random = seed
    }

    package mutating func advance(at now: TimeInterval, animated: Bool) {
        let current = sample(at: now)
        origin = current.position
        velocity = current.speed
        target = recent.isEmpty ? Self.opening : nextPose()
        start = animated && !recent.isEmpty ? now : nil
        recent.insert(target, at: 0)
        if recent.count > 6 { recent.removeLast() }
    }

    package func isMoving(at now: TimeInterval) -> Bool {
        guard let start else { return false }
        return now - start < 0.52
    }

    package mutating func settle() { start = nil }

    package func shape(at now: TimeInterval) -> PaperShape {
        let (position, speed) = sample(at: now)
        let energy = 0.35 * hypot(speed[4], speed[5]) + 0.035 * abs(speed[7])
        return PaperShape(position, movement: min(1, energy))
    }

    // Analytical critically damped springs preserve velocity across rapid input.
    private func sample(at now: TimeInterval) -> (position: Pose, speed: Pose) {
        guard let start, isMoving(at: now) else { return (target, .zero) }
        let age = max(0, now - start)
        let offset = origin - target
        let slope = velocity + Self.rates * offset
        let displacement = offset + slope * age
        var decay = Pose.zero
        for i in decay.indices { decay[i] = exp(-Self.rates[i] * age) }
        return (target + displacement * decay, (slope - Self.rates * displacement) * decay)
    }

    private mutating func nextPose() -> Pose {
        var best: Pose?
        var bestScore = -Double.infinity
        for _ in 0..<40 {
            let pose = candidate()
            let score = separation(of: pose)
            guard score > bestScore, PaperShape(pose).isLegible() else { continue }
            if score >= 1 { return pose }
            bestScore = score
            best = pose
        }
        if let best { return best }
        // Keep input latency bounded even if every candidate is occluded.
        var fallback = Self.opening
        fallback[4] = (recent.first?[4] ?? 0) > 0 ? -0.19 : 0.19
        return fallback
    }

    private mutating func candidate() -> Pose {
        var p = Pose.zero
        for i in p.indices { p[i] = random.between(-1, 1) }
        let angle = random.between(0, 2 * .pi)
        let offset = random.between(0.076, 0.275)
        p[4] = offset * cos(angle)
        p[5] = offset * sin(angle)
        if offset < 0.135 { p[6] = -abs(p[6]) }
        p[0] = max(-0.62, min(1.12, p[0] + 0.42 - p[4] * 1.35))
        p[1] = min(0.56, p[1] - 0.11)
        p[8] = random.between(-0.48, 1.46)
        p[12] = random.between(-0.98, 0.54)
        return p
    }

    private func separation(of pose: Pose) -> Double {
        var score = Double.infinity
        for (index, previous) in recent.enumerated() {
            let d = pose - previous
            let moon = hypot(d[4], d[5])
            let disc = hypot(hypot(d[0] * 0.165, d[1] * 0.082), d[2] * 0.092)
            let hills = hypot(hypot(d[8] * 0.16, d[9] * 0.09), d[10] * 0.11)
            let change = moon + disc * 0.7 + hills * 0.47
            if index == 0 {
                score = min(moon / 0.17, disc / 0.079, hills / 0.105, change / 0.396)
            } else {
                score = min(score, change / 0.318)
            }
        }
        return score
    }
}
