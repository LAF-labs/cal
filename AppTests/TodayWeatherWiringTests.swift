import Foundation
import Testing
import CalDesign
@testable import Cal

/// Owner comments of 2026-12-14 on Today, as wired in App/.
@MainActor
struct TodayWeatherWiringTests {
    /// "배경 그라데이션 삭제": the shell draws one plain background, no sun glow on Today.
    @Test func backgroundHasNoGlow() {
        #expect(RootView.background.glow == false)
    }

    /// The weather sentence needs When-In-Use location: the purpose string ships in EN and KO, and the
    /// prompt defaults to approximate location.
    @Test func locationPurposeStringIsLocalized() throws {
        let bundle = Bundle.main
        // `infoDictionary` is the unlocalized Info.plist (English source); the simulator may run in Korean.
        let info = try #require(bundle.infoDictionary)
        let english = try #require(info["NSLocationWhenInUseUsageDescription"] as? String)
        #expect(english.contains("weather"))
        #expect(info["NSLocationDefaultAccuracyReduced"] as? Bool == true)
        let path = try #require(bundle.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: "ko"))
        let korean = try #require(NSDictionary(contentsOfFile: path)?["NSLocationWhenInUseUsageDescription"] as? String)
        #expect(korean.contains("날씨"))
    }
}
