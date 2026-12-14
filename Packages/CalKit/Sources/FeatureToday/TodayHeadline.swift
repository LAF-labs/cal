import SwiftUI
import CalCore
import CalDesign

/// Draws `TodayHeadline` (CalEngine) for the selected day: the weather and the number of events,
/// "☂ 오후에 비 소식이 있어요. / ▬▬ 일정 2개 있어요.", or on a free day the fuller weather line and
/// the high and low; without a forecast the schedule line "☀ 오늘은 ▬ 일정 3개, 바쁜 하루예요.".
///
/// Headline-scale beads (10/15/26 by length; all-day reads as an hour) for the events; the count
/// changes with a numeric transition.
struct TodayHeadlineView: View {
    let headline: TodayHeadline
    let colorFor: (CalCategory.ID) -> Color

    @Environment(\.dynamicTypeSize) private var typeSize

    static let weatherIconID = "weatherIcon"

    var body: some View {
        let style = CalTextStyle.headline
        let scaled = style.scaled(for: min(typeSize, .accessibility2))
        let iconSize = 27 * scaled.size / style.size
        let (first, rest) = Self.splitFirstLine(tokens(iconSize: iconSize))
        VStack(alignment: .leading, spacing: 0) {
            // Only the first line shares its row with the gear button (44 pt + 8); the lines
            // under it use the full width.
            SentenceHeadline(first, style: style, custom: custom(iconSize: iconSize))
                .padding(.trailing, 52)
            if !rest.isEmpty {
                SentenceHeadline(rest, style: style, custom: custom(iconSize: iconSize))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The headline stops growing at AX2 so a sentence still fits on a few lines.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headline.spoken)
        .accessibilityAddTraits(.isHeader)
        .animation(.easeInOut(duration: 0.2), value: headline.day)
    }

    /// Tokens up to the first line break, and those after it.
    static func splitFirstLine(_ tokens: [SentenceToken]) -> ([SentenceToken], [SentenceToken]) {
        guard let i = tokens.firstIndex(where: { if case .lineBreak = $0 { true } else { false } }) else { return (tokens, []) }
        return (Array(tokens[..<i]), Array(tokens[(i + 1)...]))
    }

    private func custom(iconSize: CGFloat) -> (String) -> AnyView {
        let scaled = CalTextStyle.headline.scaled(for: min(typeSize, .accessibility2))
        return { id in AnyView(customView(id, iconSize: iconSize, scaled: scaled)) }
    }

    @ViewBuilder
    private func customView(_ id: String, iconSize: CGFloat, scaled: CalTextStyle) -> some View {
        if id == Self.weatherIconID, case .weather(let icon)? = headline.icon {
            Image(systemName: Self.symbol(icon))
                .symbolRenderingMode(.monochrome)
                .font(.system(size: iconSize * 0.86, weight: .regular))
                .foregroundStyle(Self.tint(icon))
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

    private func tokens(iconSize: CGFloat) -> [SentenceToken] {
        let lead: [SentenceToken] = switch headline.icon {
        case .weather?: [.custom(id: Self.weatherIconID)]
        case .moon?: [.icon("moon", CalColor.lilac, size: iconSize)]
        case .sun?: [.icon("sunf", CalColor.sun, size: iconSize)]
        case nil: []
        }
        // The few words after an event count ("바쁜 하루예요.", "— a full day.") wrap as one piece,
        // so a line never ends up holding one lone word.
        var out = lead
        var afterCount = false
        for group in headline.groups {
            if afterCount, case .single(.words(let text, let muted)) = group,
               text.split(separator: " ").count <= 4 {
                out.append(.phrase([.words(text, muted ? .muted : .primary)]))
            } else {
                out.append(token(group))
            }
            afterCount = Self.endsWithCount(group)
        }
        return out
    }

    private static func endsWithCount(_ group: TodayHeadline.Group) -> Bool {
        switch group {
        case .single(.count), .pair(_, .count): true
        default: false
        }
    }

    /// SF Symbols for the weather icons (canvas board 14; the app's own icon set has no weather).
    static func symbol(_ icon: WeatherIcon) -> String {
        switch icon {
        case .clear: "sun.max.fill"
        case .clearNight: "moon.stars.fill"
        case .partlyCloudy: "cloud.sun.fill"
        case .partlyCloudyNight: "cloud.moon.fill"
        case .cloudy: "cloud.fill"
        case .rain: "cloud.rain.fill"
        case .heavyRain: "cloud.heavyrain.fill"
        case .thunderstorm: "cloud.bolt.rain.fill"
        case .snow: "snowflake"
        case .fog: "cloud.fog.fill"
        case .wind: "wind"
        case .cold: "thermometer.snowflake"
        case .hot: "thermometer.sun.fill"
        }
    }

    /// Sun yellow, clouds grey, rain and cold blue, snow and night lilac, heat coral; thunder
    /// amber, fog slate, wind teal (board 14).
    static func tint(_ icon: WeatherIcon) -> Color {
        switch icon {
        case .clear, .partlyCloudy: CalColor.sun
        case .clearNight, .partlyCloudyNight, .snow: CalColor.lilac
        case .cloudy: CalColor.text2
        case .rain, .heavyRain, .cold: CalColor.blue
        case .thunderstorm: CalColor.amber
        case .fog: CalColor.slate
        case .wind: CalColor.teal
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
