import CoreGraphics
import Testing
@testable import Ghostty

struct WindowGridTests {
    private func shape(_ count: Int, _ width: CGFloat, _ height: CGFloat) -> String {
        let grid = WindowGrid(count: count, size: CGSize(width: width, height: height))
        return "\(grid.columns)x\(grid.rows)"
    }

    @Test func landscapeScreen() {
        // 1920x1080 without the menu bar.
        let shapes = (1...12).map { shape($0, 1920, 1050) }
        #expect(shapes == [
            "1x1", "2x1", "3x1", "2x2", "3x2", "3x2",
            "4x2", "4x2", "3x3", "5x2", "4x3", "4x3",
        ])
    }

    @Test func portraitScreen() {
        #expect(shape(2, 1080, 1890) == "1x2")
        #expect(shape(6, 1080, 1890) == "2x3")
    }

    @Test func ultrawideScreen() {
        #expect(shape(4, 3440, 1415) == "4x1")
        #expect(shape(6, 3440, 1415) == "3x2")
    }

    @Test func sixFramesFillTheArea() {
        let area = CGRect(x: 0, y: 30, width: 1920, height: 1050)
        let grid = WindowGrid(count: 6, size: area.size)
        let frames = grid.frames(in: area)
        #expect(frames == [
            CGRect(x: 0, y: 555, width: 640, height: 525),
            CGRect(x: 640, y: 555, width: 640, height: 525),
            CGRect(x: 1280, y: 555, width: 640, height: 525),
            CGRect(x: 0, y: 30, width: 640, height: 525),
            CGRect(x: 640, y: 30, width: 640, height: 525),
            CGRect(x: 1280, y: 30, width: 640, height: 525),
        ])
    }

    @Test func lastRowIsWider() {
        let area = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let grid = WindowGrid(count: 5, size: area.size)
        #expect(grid.rowCounts == [3, 2])
        let frames = grid.frames(in: area)
        #expect(frames[3] == CGRect(x: 0, y: 0, width: 960, height: 540))
        #expect(frames[4] == CGRect(x: 960, y: 0, width: 960, height: 540))
    }

    @Test func gapIsBetweenWindowsAndAtEdges() {
        let area = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let grid = WindowGrid(count: 2, size: area.size, gap: 10)
        #expect(grid.frames(in: area, gap: 10) == [
            CGRect(x: 10, y: 10, width: 485, height: 480),
            CGRect(x: 505, y: 10, width: 485, height: 480),
        ])
    }

    @Test func framesAreWholePointsAndShareEdges() {
        let area = CGRect(x: 0, y: 0, width: 1000, height: 400)
        let grid = WindowGrid(count: 3, size: area.size)
        let frames = grid.frames(in: area)
        #expect(frames.allSatisfy { $0 == $0.integral })
        #expect(frames[0].maxX == frames[1].minX)
        #expect(frames[1].maxX == frames[2].minX)
        #expect(frames[2].maxX == area.maxX)
    }

    @Test func hugeGapStillGivesFrames() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 100)
        let grid = WindowGrid(count: 4, size: area.size, gap: 1000)
        let frames = grid.frames(in: area, gap: 1000)
        #expect(frames.count == 4)
        #expect(frames.allSatisfy { $0.width.isFinite && $0.height.isFinite })
    }

    /// 1920x1080 without the menu bar.
    private let screen = CGRect(x: 0, y: 0, width: 1920, height: 1050)

    @Test func tilingTiledWindowsKeepsThem() {
        for count in 1...12 {
            let grid = WindowGrid(count: count, size: screen.size)
            let frames = grid.frames(in: screen)
            let shuffled = frames.shuffled()
            #expect(grid.place(shuffled, in: screen) == shuffled)
        }
    }

    @Test func newWindowTakesTheCellOfAClosedOne() {
        // Eight windows tiled 4x2; the top left one is closed and a new one
        // opened. Wherever the new window is, it fills the gap and the
        // others stay.
        let cells = WindowGrid(count: 8, size: screen.size).frames(in: screen)
        let kept = Array(cells.dropFirst())
        for x in stride(from: 0, through: 1200, by: 150) {
            for y in stride(from: 0, through: 500, by: 125) {
                let new = CGRect(x: CGFloat(x), y: CGFloat(y), width: 720, height: 550)
                let windows = kept + [new]
                let grid = WindowGrid(count: windows.count, size: screen.size)
                #expect(grid.place(windows, in: screen) == kept + [cells[0]])
            }
        }
    }

    @Test func newWindowOnTopOfATiledOneTakesTheFreeCell() {
        // The new window is exactly where a tiled one is.
        let cells = WindowGrid(count: 6, size: screen.size).frames(in: screen)
        let kept = Array(cells.dropLast())
        let windows = kept + [cells[2]]
        let grid = WindowGrid(count: 6, size: screen.size)
        #expect(grid.place(windows, in: screen) == kept + [cells[5]])
    }

    @Test func closingAWindowShortensItsRow() {
        // Eight windows tiled 4x2 and the top left one closed: the other
        // three on the top row widen to fill it, and the bottom row stays.
        let cells = WindowGrid(count: 8, size: screen.size).frames(in: screen)
        let windows = Array(cells.dropFirst())
        let grid = WindowGrid(count: 7, size: screen.size)
        #expect("\(grid.columns)x\(grid.rows)" == "4x2")
        let placed = grid.place(windows, in: screen)
        #expect(Array(placed[3...]) == Array(cells[4...]))
        #expect(placed[0...2].allSatisfy { $0.maxY == screen.maxY && $0.width == 640 })
        #expect(placed[0].minX == 0 && placed[2].maxX == screen.maxX)
    }

    @Test func lastRowIsShortWhenItCostsTheSame() {
        // Three windows in a column in the middle of the area move alike
        // whichever row of the 2x2 grid is short, so the last one is.
        let area = CGRect(x: 0, y: 0, width: 1200, height: 1050)
        let windows = (0..<3).map { i in
            CGRect(x: 400, y: 25 + CGFloat(i) * 350, width: 400, height: 300)
        }
        let grid = WindowGrid(count: 3, size: area.size)
        #expect(grid.rowCounts == [2, 1])
        let placed = grid.place(windows, in: area)
        #expect(placed.filter { $0.width == 600 }.count == 2)
        #expect(placed.filter { $0.width == 1200 }.map(\.minY) == [0])
    }

    @Test func windowsGoToTheCellsNearThem() {
        // Four windows in the corners of the screen, given in another order,
        // each go to the cell in their corner.
        let corners = [
            CGRect(x: 1500, y: 0, width: 400, height: 300),
            CGRect(x: 0, y: 700, width: 400, height: 300),
            CGRect(x: 0, y: 0, width: 400, height: 300),
            CGRect(x: 1500, y: 700, width: 400, height: 300),
        ]
        let grid = WindowGrid(count: 4, size: screen.size)
        let placed = grid.place(corners, in: screen)
        for (window, cell) in zip(corners, placed) {
            #expect(cell.contains(CGPoint(x: window.midX, y: window.midY)))
        }
    }

    @Test func cascadeIsTiledRowByRow() {
        // Each window lower and to the right of the one before, from near
        // the top left and from the middle of the screen.
        for (left, top) in [(100, 950), (600, 850)] as [(CGFloat, CGFloat)] {
            for count in [4, 6, 8] {
                let cascade = (0..<count).map { i in
                    CGRect(x: left + CGFloat(i) * 30, y: top - 500 - CGFloat(i) * 30, width: 800, height: 500)
                }
                let grid = WindowGrid(count: count, size: screen.size)
                #expect(grid.place(cascade, in: screen) == grid.frames(in: screen))
            }
        }
    }

    @Test func cheapestAssignmentMatchesEveryPermutation() {
        var generator = SystemRandomNumberGenerator()
        for n in 1...6 {
            for _ in 0..<20 {
                let cost = (0..<n).map { _ in
                    (0..<n).map { _ in Double.random(in: 0..<100, using: &generator).rounded() }
                }
                let assignment = WindowGrid.cheapestAssignment(cost)
                #expect(Set(assignment) == Set(0..<n))
                let total = assignment.enumerated().reduce(0) { $0 + cost[$1.offset][$1.element] }
                #expect(total == Self.permutations(n).map { p in
                    p.enumerated().reduce(0) { $0 + cost[$1.offset][$1.element] }
                }.min())
            }
        }
    }

    private static func permutations(_ n: Int) -> [[Int]] {
        guard n > 0 else { return [[]] }
        return permutations(n - 1).flatMap { p in
            (0...p.count).map { i in
                var q = p
                q.insert(n - 1, at: i)
                return q
            }
        }
    }
}
