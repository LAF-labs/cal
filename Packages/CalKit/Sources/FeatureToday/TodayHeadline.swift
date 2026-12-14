import SwiftUI
import CalCore
import CalDesign

/// Draws `TodayHeadline` (CalEngine) for the selected day: "☁ 오늘은 흐려요. / 최고 4° · 최저 −3°",
/// or without a forecast the short schedule line "☀ 오늘은 ▬ 일정 3개, ○ 할 일 2개 있어요.".
///
/// Headline-scale beads (10/15/26 by length; all-day reads as an hour) for the events, rings for
/// the open tasks. Ticking a task removes its ring and counts down with a numeric transition.
struct TodayHeadlineView: View {
    let headline: TodayHeadline
    let colorFor: (CalCategory.ID) -> Color

    @Environment(\.dynamicTypeSize) private var typeSize

    static let weatherIconID = "weatherIcon"

    var body: some View {
        let style = CalTextStyle.headline
        let scaled = style.scaled(for: min(typeSize, .accessibility2))
        let iconSize = 27 * scaled.size / style.size
        SentenceHeadline(tokens(iconSize: iconSize), style: style) { id in
            if id == Self.weatherIconID, case .weather(let word)? = headline.icon {
                Image(systemName: Self.symbol(word))
                    .symbolRenderingMode(.monochrome)
                    .font(.system(size: iconSize * 0.86, weight: .regular))
                    .foregroundStyle(Self.tint(word))
                    .frame(width: iconSize, height: iconSize)
                    .offset(y: -2)
                    .padding(.trailing, 2)
            } else if case let .count(text, value, _, suffix)? = headline.countPiece(id) {
                Text(text + suffix)
                    .font(scaled.font)
                    .tracking(scaled.tracking)
                    .foregroundStyle(CalColor.text)
                    .contentTransition(.numericText(value: Double(value)))
            }
        }
        // The first line shares its row with the gear button (44 pt + 8).
        .padding(.trailing, 52)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The headline stops growing at AX2 so a sentence still fits on a few lines.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headline.spoken)
        .accessibilityAddTraits(.isHeader)
        .animation(.easeInOut(duration: 0.2), value: headline.day)
    }

    private func tokens(iconSize: CGFloat) -> [SentenceToken] {
        let lead: [SentenceToken] = switch headline.icon {
        case .weather?: [.custom(id: Self.weatherIconID)]
        case .moon?: [.icon("moon", CalColor.lilac, size: iconSize)]
        case .sun?: [.icon("sunf", CalColor.sun, size: iconSize)]
        case nil: []
        }
        return lead + headline.groups.map(token)
    }

    /// SF Symbols for the six weather words (the app's own icon set has no rain or snow).
    static func symbol(_ word: WeatherWord) -> String {
        switch word {
        case .clear: "sun.max.fill"
        case .cloudy: "cloud.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "snowflake"
        case .cold: "thermometer.snowflake"
        case .hot: "thermometer.sun.fill"
        }
    }

    static func tint(_ word: WeatherWord) -> Color {
        switch word {
        case .clear: CalColor.sun
        case .cloudy: CalColor.text2
        case .rain, .cold: CalColor.blue
        case .snow: CalColor.lilac
        case .hot: CalColor.coral
        }
    }

    private func token(_ group: TodayHeadline.Group) -> SentenceToken {
        switch group {
        case .single(let piece): token(piece)
        case .pair(let a, let b): .phrase([token(a), token(b)])
        }
    }

    private func token(_ piece: TodayCopy.Piece) -> SentenceToken {
        switch piece {
        case .words(let text, let muted): .words(text, muted ? .muted : .primary)
        case .eventBeads:
            .beads(headline.events.prefix(TodayHeadline.maxMarks).map { BeadMark.event($0, color: colorFor($0.categoryID), scale: .headline) }, .headline)
        case .taskRings:
            .beads(headline.openTasks.prefix(TodayHeadline.maxMarks).map { BeadMark.task($0, color: colorFor($0.categoryID)) }, .headline)
        case .count(_, _, let id, _): .custom(id: id)
        case .lineBreak: .lineBreak
        }
    }
}

/// WeatherKit attribution, kept small at the end of the page: the Apple Weather mark (from
/// WeatherKit's URLs, light or dark) and the legal "other data sources" link. Shown only while the
/// headline shows weather.
struct WeatherCreditView: View {
    let credit: WeatherCredit
    let copy: TodayCopy

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 10) {
            mark
                .accessibilityLabel(copy.weatherMark(credit.serviceName))
            Button(copy.weatherLegal) { openURL(credit.legalPageURL) }
                .font(CalFont.font(.text, size: 12, weight: .regular))
                .foregroundStyle(CalColor.text3)
                .underline()
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isLink)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var mark: some View {
        let url = colorScheme == .dark ? credit.markDarkURL : credit.markLightURL
        if let url {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFit()
                } else {
                    textMark
                }
            }
            .frame(height: 12)
        } else {
            textMark
        }
    }

    /// Until WeatherKit's mark image loads (or offline): the service name as text.
    private var textMark: some View {
        Text(verbatim: "\u{F8FF}Weather")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(CalColor.text2)
    }
}
