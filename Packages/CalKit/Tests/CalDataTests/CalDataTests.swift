import Testing
@testable import CalData

@Suite struct CalDataTests {
    @Test func moduleLoads() {
        #expect(CalDataModule.name == "CalData")
    }
}
