import SwiftUI
import UIKit
import CalDesign

// Text scales in CalDesign (`calFont`, `SentenceHeadline`). Today only scales geometry with
// Dynamic Type: the timeline stretches so wrapped text fits, rows allow more lines.

/// Geometry factors for the current Dynamic Type size (`.large` → 1), on the same curve as
/// CalDesign's text (UIFontMetrics, body).
struct TodayScale: Equatable {
    /// Body text growth relative to the design size.
    var body: CGFloat

    init(_ size: DynamicTypeSize) {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        body = UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: traits) / 100
    }

    static let standard = TodayScale(.large)

    /// Timeline points per prototype pixel: 0.875, stretched for larger text so two lines fit.
    var time: CGFloat { TimelineLayout.baseScale * max(1, body) }

    /// Larger text may wrap titles instead of truncating them.
    var titleLines: Int { body > 1.05 ? 3 : 1 }
}

extension EnvironmentValues {
    @Entry var todayScale = TodayScale.standard
    /// The forecast behind the headline, shared by the app (Today's model is recreated on every tab
    /// switch; this isn't). Nil: no weather, the headline says the schedule.
    @Entry public var todayWeather: TodayWeather? = nil
}

enum TodayMotion {
    /// The prototype's `cubic-bezier(.22,.78,.19,1)`.
    static let ease = Animation.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.3)
    static let toggle = Animation.spring(duration: 0.36, bounce: 0.15)
}

/// Today's vertical rhythm, on the 8 pt grid. Roomier than the prototype (owner: the page felt
/// tight top to bottom): more air under the status bar, between the sections and at the end.
enum TodaySpacing {
    /// Below the status bar, above the greeting.
    static let top: CGFloat = 28
    /// Headline → week strip (weekday initials).
    static let headlineToWeek: CGFloat = 48
    /// Week strip beads → schedule card.
    static let weekToSchedule: CGFloat = 40
    /// Schedule card → tasks card.
    static let scheduleToTasks: CGFloat = 24
    /// Last card → the weather credit (Apple Weather mark + legal link).
    static let credit: CGFloat = 16
    /// Below the last card, before the shell's inset for the tab island.
    static let bottom: CGFloat = 48
}
