import Testing
@testable import Squint

/// Careful Mode's merge: the model's characters with Squint's indentation.
struct CarefulReaderTests {
    @Test func linesTakeSquintsIndentation() {
        let model = "def f(x):\n\tif x:\n\t\treturn 1\n\treturn 0"
        let squint = "def f(x):\n    if x:\n\n        retum 1\n    return 0" // a blank line and a misread of Squint's own
        #expect(CarefulReader.merged(model: model, squint: squint) == "def f(x):\n    if x:\n        return 1\n    return 0")
    }

    @Test func aLineWithNoCloseMatchKeepsItsOwnIndentation() {
        let model = "func f() {\n  print(\"only the model saw this\")\n}"
        let squint = "func f() {\n}"
        #expect(CarefulReader.merged(model: model, squint: squint) == model)
    }

    @Test func aFenceAroundTheWholeAnswerIsDropped() {
        #expect(CarefulReader.unfenced("```swift\nlet x = 1\n```\n") == "let x = 1")
        #expect(CarefulReader.unfenced("let x = 1\n") == "let x = 1")
        #expect(CarefulReader.unfenced("```\n```") == "")
    }
}
