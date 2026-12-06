import SwiftUI
import Testing
@testable import curse

@Suite("Motif icons")
struct MotifTests {
    /// Every motif draws something, stays on its 24-point grid, and is big enough to read at tab-bar size.
    @Test(arguments: Motif.allCases)
    func drawsInsideTheGrid(_ motif: Motif) {
        let bounds = MotifShape.design(motif).boundingRect
        let grid = CGRect(x: 0, y: 0, width: MotifShape.grid, height: MotifShape.grid)
        #expect(!bounds.isEmpty, "\(motif) is empty")
        #expect(grid.insetBy(dx: -0.01, dy: -0.01).contains(bounds), "\(motif) leaves the grid: \(bounds)")
        #expect(max(bounds.width, bounds.height) >= 16, "\(motif) is too small: \(bounds)")
    }

    @Test func everyTabHasItsOwnMotif() {
        #expect(Set(AppTab.allCases.map(\.motif)).count == AppTab.allCases.count)
    }
}
