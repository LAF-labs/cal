import Foundation
import CalCore
import CalData

/// What to tell the user at launch when the data layer couldn't open the store normally (RL-2,
/// `CalDataStack.recovery`). Without it, the only sign is Settings › iCloud "storage unavailable".
enum StoreNotice: Equatable {
    /// The store on disk was damaged (or newer) and moved aside; Cal started a fresh one.
    case rebuilt(fromICloud: Bool)
    /// It couldn't be opened right now and was left in place: Cal runs in memory, saves nothing,
    /// and the next launch tries again.
    case unavailable(StoreOpenProblem)

    /// Nil when the store opened normally.
    init?(_ recovery: StoreRecovery) {
        switch recovery {
        case .none: return nil
        case let .movedAside(_, _, rebuildsFromICloud): self = .rebuilt(fromICloud: rebuildsFromICloud)
        case let .unavailable(problem): self = .unavailable(problem)
        }
    }

    /// The alert's words in `locale`'s language (the app's `Localizable` table, `notice.*`).
    func title(locale: Locale) -> String {
        let l = Localizer(locale: locale, bundle: .main)
        switch self {
        case .rebuilt: return l("notice.rebuilt.title")
        case .unavailable(.locked): return l("notice.locked.title")
        case .unavailable(.diskFull): return l("notice.diskFull.title")
        case .unavailable(.newerVersion): return l("notice.newerVersion.title")
        case .unavailable: return l("notice.unavailable.title")
        }
    }

    func message(locale: Locale) -> String {
        let l = Localizer(locale: locale, bundle: .main)
        let notSaved = l("notice.notSaved")
        switch self {
        case .rebuilt(let fromICloud):
            return l("notice.rebuilt.message", fromICloud ? l("notice.rebuilt.iCloud") : "")
        case .unavailable(.locked):
            return l("notice.locked.message") + notSaved
        case .unavailable(.diskFull):
            return l("notice.diskFull.message") + notSaved
        case .unavailable(.newerVersion):
            return l("notice.newerVersion.message") + notSaved
        case .unavailable:
            return l("notice.unavailable.message") + notSaved + l("notice.unavailable.support")
        }
    }
}

/// Where a notification tap's editor request goes (RL-3): straight to the editor, or held until
/// the open sheet closes, so a draft being typed is never replaced without asking.
enum EditorRequestRoute: Equatable {
    case openNow
    case waitForSheet
    case waitForStore

    static func route(isLoading: Bool, sheetOpen: Bool) -> EditorRequestRoute {
        if isLoading { return .waitForStore }
        return sheetOpen ? .waitForSheet : .openNow
    }
}
