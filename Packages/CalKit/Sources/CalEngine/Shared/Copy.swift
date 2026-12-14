import Foundation
import CalCore

/// Settings' words (table `Settings` in CalEngine's bundle; the English text is the key):
/// `copy("Off")`, `copy("Version %@", version)`. Follows `clock.locale`, like dates and the
/// editor, so words and date formats never mix languages.
public struct Copy: Sendable {
    let l: Localizer

    public init(_ locale: Locale) { l = Localizer(locale: locale, bundle: .module, table: "Settings") }

    public var locale: Locale { l.locale }

    public func callAsFunction(_ key: String) -> String { l(key) }

    public func callAsFunction(_ key: String, _ args: any CVarArg...) -> String { l.format(key, args) }
}

extension Clock {
    public var copy: Copy { Copy(locale) }
}
