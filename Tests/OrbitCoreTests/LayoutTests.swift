import CoreGraphics
import Foundation
import Testing
@testable import OrbitCore

@Test("Dock resizing keeps the frozen position, moving or shrinking the available area can cancel it")
func changingAvailableFrame() {
    let area = CGRect(x: 0, y: 0, width: 1652, height: 1073)
    let l = OrbitLayout(count: 12, shortEdge: area.height)
    #expect(l.dialFrame(in: area) == CGRect(x: 636, y: 347, width: 380, height: 380))
    #expect(l.canStay(centeredIn: area, on: CGRect(x: 0, y: 0, width: 1653, height: 1073)))
    #expect(l.canStay(centeredIn: area, on: area.insetBy(dx: 40, dy: 40)))
    #expect(!l.canStay(centeredIn: area, on: area.offsetBy(dx: 900, dy: 0)))
    #expect(!l.canStay(centeredIn: area, on: area.insetBy(dx: 100, dy: 280)))
    let left = area.offsetBy(dx: -1800, dy: 10)
    #expect(l.canStay(centeredIn: left, on: left.insetBy(dx: 8, dy: 6)))
    #expect(!l.canStay(centeredIn: left, on: area))
}

@Test("Each page is balanced, fits its screen, and every icon hits exactly its own sector")
func allPages() {
    for edge: CGFloat in [360, 480, 560, 720, 768, 800, 900, 1117, 1600] {
        for count in [1, 2, 3, 5, 6, 7, 10, 12, 14, 16, 18, 20, 21, 22, 23, 25, 30, 48, 71, 99, 120] {
            let l = OrbitLayout(count: count, shortEdge: edge)
            #expect(l.diameter <= min(520, floor(0.65 * edge)))
            #expect(l.iconSize >= 38)
            #expect(l.core > l.deadZone)
            #expect(l.pages.flatMap { $0 } == Array(0..<count))
            #expect(l.pages.first!.count - l.pages.last!.count <= 1)
            for (page, slots) in l.pages.enumerated() {
                #expect(slots.count <= l.capacity)
                #expect(l.hit(l.center, page: page) == nil)
                for i in slots {
                    let p = l.position(of: i)
                    #expect(l.page(of: i) == page)
                    #expect(l.hit(p, page: page) == i)
                    #expect(l.page(of: l.turned(from: i, pages: 1)) == (page + 1) % l.pageCount)
                    if i != slots.lowerBound {
                        let q = l.position(of: i - 1)
                        #expect(hypot(p.x - q.x, p.y - q.y) >= l.iconSize * 1.05)
                    }
                }
            }
        }
    }
}

@Test("The dial grows until the cap, including transitions between pages")
func growth() {
    var previous: CGFloat = 0
    for n in 1...90 {
        let d = OrbitLayout(count: n, shortEdge: 900).diameter
        #expect(d >= previous)
        previous = d
    }
    for (n, d): (Int, CGFloat) in [(6, 300), (12, 380), (18, 480), (30, 520)] {
        #expect(OrbitLayout(count: n, shortEdge: 900).diameter == d)
    }
}

@Test("Polar coordinates start at noon, Safari at two, zTodo at three")
func clockwise() {
    let l = OrbitLayout(count: 12, shortEdge: 900)
    #expect(abs(l.angle(of: 2) - .pi / 3) < 0.000001)
    #expect(abs(l.position(of: 3).y - l.radius) < 0.000001)
    #expect(l.position(of: 6).y > l.radius)
    #expect(l.hit(CGPoint(x: 0, y: 0), page: 0) == nil)
    let boundary = l.point(angle: .pi / 12 + 0.01, distance: l.orbit)
    #expect(l.hit(boundary, page: 0) == 1)
    #expect(l.hit(boundary, page: 0, held: 0) == 0)
    let wrapped = l.point(angle: -.pi / 12 - 0.01, distance: l.orbit)
    #expect(l.hit(wrapped, page: 0, held: 0) == 0)
    #expect(l.hit(wrapped, page: 0) == 11)
}

@Test("A parked or slightly drifting cursor cannot undo keyboard navigation")
func pointer() {
    let l = OrbitLayout(count: 12, shortEdge: 900)
    let p = l.position(of: 3)
    var pointer = PointerIntent(at: p)
    let parked = pointer.moved(p, in: l, page: 0)
    #expect(parked == nil)
    let drift = pointer.moved(CGPoint(x: p.x + 1, y: p.y - 1), in: l, page: 0)
    #expect(drift == nil)
    let central = pointer.moved(l.center, in: l, page: 0)
    #expect(central == nil)
    let aimed = pointer.moved(l.position(of: 4), in: l, page: 0)
    #expect(aimed == 4)
}

@Test("One precise scroll gesture produces at most one page turn, never momentum")
func wheel() {
    var wheel = WheelIntent()
    let small = wheel.push(delta: -8, at: 0, precise: true, began: true, momentum: false)
    #expect(small == nil)
    let threshold = wheel.push(delta: -18, at: 0.02, precise: true, began: false, momentum: false)
    #expect(threshold == -1)
    let continuation = wheel.push(delta: -52, at: 0.08, precise: true, began: false, momentum: false)
    #expect(continuation == nil)
    let inertia = wheel.push(delta: -98, at: 1, precise: true, began: false, momentum: true)
    #expect(inertia == nil)
    let opposite = wheel.push(delta: 36, at: 2, precise: true, began: true, momentum: false)
    #expect(opposite == 1)
}
