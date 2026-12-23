import Foundation
import Testing
@testable import OrbitCore

@Test("A new presentation or selection creates a distinct, readable paper cut")
func paperSequence() {
    var motion = PaperMotion(seed: Variation("paper sequence"))
    var recent = [PaperShape]()
    for step in 0..<1_000 {
        let time = Double(step)
        motion.advance(at: time, animated: false)
        let shape = motion.shape(at: time)
        #expect(!recent.suffix(6).contains(shape))
        #expect(shape.isLegible(grid: 0.031, minimum: 0.03))
        #expect(!motion.isMoving(at: time))
        recent.append(shape)
    }
}

@Test("Reduce Motion arrives at the same artwork without playing intermediate frames")
func reducedPaper() {
    var normal = PaperMotion(seed: Variation("reduced"))
    var reduced = normal
    normal.advance(at: 0, animated: true)
    reduced.advance(at: 0, animated: false)
    #expect(normal.shape(at: 0) == .opening)
    #expect(!normal.isMoving(at: 0))
    normal.advance(at: 1, animated: true)
    reduced.advance(at: 1, animated: false)
    let target = reduced.shape(at: 1)
    #expect(target != .opening)
    #expect(!reduced.isMoving(at: 1))
    #expect(normal.isMoving(at: 1.1))
    #expect(normal.shape(at: 1.1) != target)
    #expect(!normal.isMoving(at: 1.53))
    #expect(normal.shape(at: 1.53) == target)
    normal.settle()
    #expect(normal.shape(at: 1.1) == target)
}

@Test("Rapid changes preserve the moving fold and settle at the latest selection")
func interruptedPaper() {
    var motion = PaperMotion(seed: Variation("interrupt"))
    var immediate = motion
    for index in 0..<100 {
        let now = Double(index) * 0.034
        let before = motion.shape(at: now)
        motion.advance(at: now, animated: true)
        immediate.advance(at: now, animated: false)
        let after = motion.shape(at: now)
        #expect(abs(after.sun.x - before.sun.x) < 1e-10)
        #expect(abs(after.moon.y - before.moon.y) < 1e-10)
        #expect(abs(after.movement - before.movement) < 1e-10)
        #expect(motion.shape(at: now + 0.53) == immediate.shape(at: now))
    }
}
