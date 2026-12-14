import Testing
@testable import FeatureEditor

/// Device-size pass (2026-12-14, tools/sizes): what the title field does with a keystroke.
/// The field is multi-line, so the keyboard's ✓ arrives as a newline.
@Suite struct TitleInputTests {
    @Test func returnOnEmptyTitleOnlyEndsEditing() {
        // Used to become " ", which hid the "New event" placeholder.
        #expect(TitleInput(old: "", new: "\n") == TitleInput(text: "", endsEditing: true))
    }

    @Test func returnAfterTextKeepsTheText() {
        #expect(TitleInput(old: "Lunch", new: "Lunch\n") == TitleInput(text: "Lunch", endsEditing: true))
        #expect(TitleInput(old: "Lunch", new: "Lu\nnch") == TitleInput(text: "Lunch", endsEditing: true))
    }

    @Test func pastedLinesStayForTheDraftToFlatten() {
        let input = TitleInput(old: "", new: "Call\nMum")
        #expect(input.endsEditing)
        #expect(input.text == "Call\nMum")   // EditorDraft.setTitle turns the newline into a space
    }

    @Test func typingDoesNotEndEditing() {
        #expect(TitleInput(old: "Lunc", new: "Lunch") == TitleInput(text: "Lunch", endsEditing: false))
    }
}
