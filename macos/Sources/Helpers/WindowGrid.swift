import CoreGraphics
import Foundation

/// A grid of windows that fills an area, used by the `tile_windows` action.
///
/// The grid leaves as few cells empty as it can while keeping each cell about
/// as wide as it is tall, so six windows on a 16:9 screen are arranged in 3
/// columns and 2 rows, and on a portrait screen in 2 columns and 3 rows. When
/// the windows don't fill every cell, one row has fewer windows and they are
/// made wider to fill it.
///
/// `place(_:in:gap:)` moves each window to a cell near where it is, so that
/// tiling moves the windows as little as it can.
struct WindowGrid: Equatable {
    let count: Int
    let columns: Int
    let rows: Int

    /// The row, from the top, that has fewer windows when they don't fill
    /// every cell. The last row unless `place(_:in:gap:)` picks another.
    var shortRow: Int

    /// How much an empty cell weighs against a cell that is not square. An
    /// empty cell makes the windows in one row wider than the others, so
    /// it is accepted only when it makes the cells much closer to square.
    /// At 0.3, nine windows on a 16:9 screen are 3x3 rather than 5x2 (with a
    /// last row of 4), while five are 3x2 rather than a row of tall columns.
    private static let emptyCellPenalty = 0.3

    /// The grid for `count` windows in an area of `size`, with `gap` between
    /// the windows and around the edges of the area.
    init(count: Int, size: CGSize, gap: CGFloat = 0) {
        precondition(count > 0)
        self.count = count

        var best: (score: Double, columns: Int)?
        for columns in 1...count {
            let rows = Self.rows(count: count, columns: columns)
            let cell = Self.cellSize(columns: columns, rows: rows, size: size, gap: gap)
            let empty = columns * rows - count
            let score = abs(log(Double(cell.width / cell.height)))
                + Self.emptyCellPenalty * Double(empty)
            if best.map({ score < $0.score }) ?? true {
                best = (score, columns)
            }
        }

        self.columns = best?.columns ?? 1
        self.rows = Self.rows(count: count, columns: self.columns)
        self.shortRow = self.rows - 1
    }

    /// The number of windows in each row from the top. Every row is full
    /// except possibly `shortRow`.
    var rowCounts: [Int] {
        let short = count - (rows - 1) * columns
        return (0..<rows).map { row in row == shortRow ? short : columns }
    }

    /// The frames of the windows in `area`, row by row from the top left.
    /// The area and frames use AppKit coordinates, where y grows upward.
    /// Frames are rounded to whole points, and windows next to each other
    /// share an edge when `gap` is 0.
    func frames(in area: CGRect, gap: CGFloat = 0) -> [CGRect] {
        let inner = Self.inset(area, by: gap)
        let rowHeight = Self.length(inner.height, parts: rows, gap: gap)

        var result: [CGRect] = []
        for (row, rowCount) in rowCounts.enumerated() {
            let top = inner.maxY - CGFloat(row) * (rowHeight + gap)
            let maxY = top.rounded()
            let minY = (top - rowHeight).rounded()
            let width = Self.length(inner.width, parts: rowCount, gap: gap)
            for column in 0..<rowCount {
                let left = inner.minX + CGFloat(column) * (width + gap)
                let minX = left.rounded()
                let maxX = (left + width).rounded()
                result.append(CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY))
            }
        }

        return result
    }

    /// The frame to move each of the windows now at `windows` to, in the
    /// same order: the cells of `frames(in:gap:)` assigned so that the
    /// windows move as little as they can in all (see `cost`). When the
    /// windows don't fill every cell, the short row is the one that moves
    /// them least, and the last row when that is a tie.
    ///
    /// It never pays to move a window that is already in a cell to make
    /// room for another, since that one could go straight to the free cell
    /// instead. So tiling tiled windows leaves them where they are, and a
    /// new window takes the cell of a window that was closed, however far
    /// it is from that cell.
    func place(_ windows: [CGRect], in area: CGRect, gap: CGFloat = 0) -> [CGRect] {
        precondition(windows.count == count)

        // Every row is full when the windows fill every cell, and then
        // which row is short changes nothing.
        let shortRows = count == columns * rows ? [shortRow] : Array((0..<rows).reversed())

        // The longest move within the area, for scaling the tie-breaking
        // part of the cost.
        let farthest = hypot(Double(area.width), Self.verticalWeight * Double(area.height))

        var best: (cost: Double, cells: [CGRect])?
        for row in shortRows {
            var grid = self
            grid.shortRow = row
            let cells = grid.frames(in: area, gap: gap)
            let costs = windows.map { window in
                cells.map { Self.cost(moving: window, to: $0, farthest: farthest) }
            }
            let assignment = Self.cheapestAssignment(costs)
            let total = assignment.enumerated().reduce(0) { $0 + costs[$1.offset][$1.element] }

            // Costs that are equal but summed in another order can differ
            // in their last bits.
            if best.map({ total < $0.cost - 1e-6 }) ?? true {
                best = (total, assignment.map { cells[$0] })
            }
        }

        return best?.cells ?? []
    }

    /// How much more moving a window up or down costs than moving it the
    /// same distance sideways. Windows are read row by row, so a window
    /// that changes rows seems to move more. This also tiles a cascade of
    /// windows, which are close together and so about equally near every
    /// cell, row by row from the top left.
    private static let verticalWeight = 2.0

    /// The cost of moving a window from `frame` to `cell`, from three parts
    /// of decreasing weight:
    ///
    /// - How far its center moves across plus `verticalWeight` times how far
    ///   it moves up or down. This obeys the triangle inequality, so a
    ///   chain of moves never costs less than a single move to the end.
    /// - A point for moving it at all, so a window already in a cell stays
    ///   when moving it along with another would cost as much, such as
    ///   when the other is between it and the free cell.
    /// - Up to half a point for the square of the distance, scaled by
    ///   `farthest`. Moves that cost the same otherwise, such as two
    ///   windows moving the same way along a row in either order, then
    ///   keep the windows in the order they were in. It is too small to
    ///   outweigh the point above, so windows in cells still stay.
    private static func cost(moving frame: CGRect, to cell: CGRect, farthest: Double) -> Double {
        if frame == cell { return 0 }
        let across = Double(abs(frame.midX - cell.midX))
        let upOrDown = verticalWeight * Double(abs(frame.midY - cell.midY))
        let squared = (across * across + upOrDown * upOrDown) / (farthest * farthest)
        return across + upOrDown + 1 + min(squared, 1) / 2
    }

    /// For each row of the square matrix `cost`, the column to choose so
    /// that each column is chosen once and the chosen costs add up to as
    /// little as they can. This is the Hungarian algorithm, which takes
    /// O(n³) time, a moment for the number of windows on a screen.
    static func cheapestAssignment(_ cost: [[Double]]) -> [Int] {
        let n = cost.count
        guard n > 0 else { return [] }
        precondition(cost.allSatisfy { $0.count == n && $0.allSatisfy(\.isFinite) })

        // Rows and columns are counted from 1 here; column 0 and row 0
        // stand for "none". `row[j]` is the row assigned to column j, and
        // `u` and `v` are the potentials of the rows and columns.
        var u = [Double](repeating: 0, count: n + 1)
        var v = [Double](repeating: 0, count: n + 1)
        var row = [Int](repeating: 0, count: n + 1)
        var previous = [Int](repeating: 0, count: n + 1)

        for i in 1...n {
            // Grow a tree of alternating paths from row i until it reaches
            // a free column, then flip the assignments along the path.
            row[0] = i
            var column = 0
            var slack = [Double](repeating: .infinity, count: n + 1)
            var used = [Bool](repeating: false, count: n + 1)
            repeat {
                used[column] = true
                let r = row[column]
                var delta = Double.infinity
                var next = 0
                for j in 1...n where !used[j] {
                    let reduced = cost[r - 1][j - 1] - u[r] - v[j]
                    if reduced < slack[j] {
                        slack[j] = reduced
                        previous[j] = column
                    }
                    if slack[j] < delta {
                        delta = slack[j]
                        next = j
                    }
                }
                for j in 0...n {
                    if used[j] {
                        u[row[j]] += delta
                        v[j] -= delta
                    } else {
                        slack[j] -= delta
                    }
                }
                column = next
            } while row[column] != 0

            repeat {
                let prior = previous[column]
                row[column] = row[prior]
                column = prior
            } while column != 0
        }

        var result = [Int](repeating: 0, count: n)
        for j in 1...n {
            result[row[j] - 1] = j - 1
        }
        return result
    }

    private static func rows(count: Int, columns: Int) -> Int {
        (count + columns - 1) / columns
    }

    private static func cellSize(columns: Int, rows: Int, size: CGSize, gap: CGFloat) -> CGSize {
        let inner = inset(CGRect(origin: .zero, size: size), by: gap)
        return CGSize(
            width: length(inner.width, parts: columns, gap: gap),
            height: length(inner.height, parts: rows, gap: gap))
    }

    /// The length of each of `parts` that fill `total` with `gap` between
    /// them, kept positive so a gap too large for the area still gives
    /// usable frames.
    private static func length(_ total: CGFloat, parts: Int, gap: CGFloat) -> CGFloat {
        max(1, (total - CGFloat(parts - 1) * gap) / CGFloat(parts))
    }

    /// `area` without `gap` on every side, or a 1x1 rect at its center if
    /// the gap is larger than the area.
    private static func inset(_ area: CGRect, by gap: CGFloat) -> CGRect {
        let inner = area.insetBy(dx: gap, dy: gap)
        if inner.isNull || inner.width < 1 || inner.height < 1 {
            return CGRect(x: area.midX, y: area.midY, width: 1, height: 1)
        }
        return inner
    }
}
