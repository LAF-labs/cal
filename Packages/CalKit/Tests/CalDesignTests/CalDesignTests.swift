import SwiftUI
import Testing
import CalCore
@testable import CalDesign

@Suite struct CalDesignTests {
    @Test func everyPickableIconExists() {
        for name in IconGuesser.pickable { #expect(CalIcon.exists(name), "missing icon \(name)") }
        for rule in IconGuesser.rules { #expect(CalIcon.exists(rule.icon), "missing icon \(rule.icon)") }
        for name in CalIcon.Name.allCases { #expect(CalIcon.exists(name.rawValue), "missing icon \(name)") }
    }

    @Test func everyIconParsesToANonEmptyPath() {
        for name in CalIcon.allNames {
            let g = IconGeometry.named(name)
            #expect(!g.stroked.isEmpty || !g.filled.isEmpty, "empty icon \(name)")
            let box = g.stroked.boundingRect.union(g.filled.boundingRect)
            #expect(box.minX >= 0 && box.maxX <= 24 && box.minY >= 0 && box.maxY <= 24, "\(name) leaves the 24 pt box: \(box)")
        }
    }

    @Test func arcsParse() {
        // "people" uses an arc for the second head; its bounds should reach x ≈ 15.8 + 1.6.
        let g = IconGeometry.named("people")
        #expect(g.stroked.boundingRect.maxX > 16.5)
    }

    @Test func beadBuckets() {
        #expect(BeadScale.mini.length(minutes: 30) == 5)
        #expect(BeadScale.mini.length(minutes: 45) == 9)
        #expect(BeadScale.mini.length(minutes: 90) == 14)
        #expect(BeadScale.headline.length(minutes: 90) == 26)
        #expect(BeadScale.agenda.length(minutes: 60) == 18)
    }

    @Test func textStylesScaleWithDynamicType() {
        #expect(CalTextStyle.body.scaled(for: .large) == .body)
        let big = CalTextStyle.headline.scaled(for: .accessibility2)
        #expect(big.size > 28 && big.lineHeight > 36)
        let small = CalTextStyle.meta.scaled(for: .xSmall)
        #expect(small.size < 13)
    }

    @Test func sentenceUnitsSplitWords() {
        let units = SentenceUnit.flatten([.words("You have", .muted), .lineBreak, .words("3 events")])
        #expect(units.count == 5)
        #expect(SentenceUnit.plainText([.words("You have"), .beads([]), .words("3 events")]) == "You have 3 events")
    }
}
