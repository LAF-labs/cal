import Testing
import SwiftUI
import CalDesign
@testable import FeatureToday

/// Device-size pass (2026-12-14, tools/sizes): Today's week strip on the narrowest phone.
@Suite struct WeekStripWidthTests {
    /// iPhone SE / mini: 375 pt wide, 20 pt gutters, the strip reaches 3 pt into each.
    static let narrowStrip: CGFloat = 375 - 2 * CalMetrics.gutter + 6

    @Test(arguments: DynamicTypeSize.allCases)
    func sevenDaysFitOnTheNarrowestPhone(_ size: DynamicTypeSize) {
        let disc = (40 * WeekStrip.scale(for: size)).rounded()
        #expect(disc * 7 <= Self.narrowStrip, "\(size): seven \(disc) pt circles need \(disc * 7) pt")
    }
}
