import AppKit
import Foundation
import Testing
@testable import Squint

/// The capture → recognize → copy journeys, end to end through Vision and the code-layout pass. Only the system's
/// selection overlay is replaced (by a rendered screenshot), and a private pasteboard stands in for the clipboard.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct CaptureModelTests {
    static let code = """
        function sum(arr) {
          let total = 0;
          for (const x of arr) {
            total += x;
          }
          return total;
        }
        """
    /// Leading spaces per line of `code`: the layout Code Mode must keep.
    static let indents = [0, 2, 2, 4, 2, 2, 0]

    private let pasteboard = NSPasteboard(name: NSPasteboard.Name("squint-model-tests-\(UUID().uuidString)"))
    private let suite = "squint-model-tests-\(UUID().uuidString)"

    private struct OverlayOpened: Error {}

    private func makeModel(screenAccess: Bool = true, openLink: @escaping @MainActor (URL) -> Void = { _ in },
                           chooseReportFolder: @escaping @MainActor (String) -> URL? = { _ in nil },
                           readCarefully: @escaping @MainActor (Data) async throws -> String = { _ in throw CarefulReader.Failure.notRunning },
                           capture: @escaping @MainActor () async throws -> URL?) throws -> CaptureModel {
        let defaults = try #require(UserDefaults(suiteName: suite))
        return CaptureModel(preferences: Preferences(defaults: defaults), pasteboard: pasteboard,
                            screenAccess: { screenAccess }, captureRegion: capture, openLink: openLink,
                            chooseReportFolder: chooseReportFolder, readCarefully: readCarefully, registersHotKey: false)
    }

    private func indents(_ text: String?) -> [Int]? {
        text?.components(separatedBy: "\n").map { $0.prefix { $0 == " " }.count }
    }

    @Test func captureCopiesCodeWithItsLayout() async throws {
        defer { pasteboard.releaseGlobally() }
        let screenshot = try CodeImage.write(Self.code)
        let model = try makeModel { screenshot }

        let text = await model.capture()

        #expect(indents(text) == Self.indents)
        #expect(text?.contains("total += x;") == true)
        #expect(pasteboard.string(forType: .string) == text)
        #expect(model.status == .copied)
        #expect(!model.isBusy)
        #expect(!FileManager.default.fileExists(atPath: screenshot.path(percentEncoded: false))) // private data deleted
    }

    @Test func reportsTheLastCaptureToAFolderTheUserPicks() async throws {
        defer { pasteboard.releaseGlobally() }
        let folder = URL.temporaryDirectory.appending(path: "squint-report-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var suggested: String?
        var opened: [URL] = []
        let model = try makeModel(openLink: { opened.append($0) }, chooseReportFolder: { suggested = $0; return folder }) {
            try CodeImage.write(Self.code)
        }
        #expect(model.lastCapture == nil)

        let text = try #require(await model.capture())
        model.reportLastCapture()

        #expect(suggested?.hasPrefix("Squint report ") == true)
        let image = try Data(contentsOf: folder.appending(path: "capture.png"))
        #expect(image.starts(with: [0x89, 0x50, 0x4E, 0x47])) // the screenshot itself, as PNG
        #expect(try String(contentsOf: folder.appending(path: "squint.txt"), encoding: .utf8) == text)
        #expect(try String(contentsOf: folder.appending(path: "correct.txt"), encoding: .utf8) == text)
        let readme = try String(contentsOf: folder.appending(path: "README.txt"), encoding: .utf8)
        #expect(readme.contains("Nothing has been sent anywhere"))
        #expect(readme.contains("Code Mode: on"))
        #expect(opened == [folder]) // shown in Finder
    }

    @Test func cancellingTheReportPanelSavesNothing() async throws {
        defer { pasteboard.releaseGlobally() }
        var opened: [URL] = []
        let model = try makeModel(openLink: { opened.append($0) }, chooseReportFolder: { _ in nil }) {
            try CodeImage.write(Self.code)
        }
        await model.capture()
        #expect(model.lastCapture != nil)

        model.reportLastCapture()

        #expect(opened.isEmpty)
        #expect(model.status == .copied) // no error either
    }

    @Test func opensTheFirstLinkOnlyWhenAsked() async throws {
        defer { pasteboard.releaseGlobally() }
        var opened: [URL] = []
        let page = "// docs: https://example.com/guide\nlet x = 1"
        let model = try makeModel(openLink: { opened.append($0) }) { try CodeImage.write(page) }

        await model.capture()
        #expect(opened.isEmpty) // off by default

        model.preferences.openFirstLink = true
        await model.capture()
        #expect(opened == [URL(string: "https://example.com/guide")])
    }

    @Test func copiesCodeAsMarkdownWhenAsked() async throws {
        defer { pasteboard.releaseGlobally() }
        let model = try makeModel { try CodeImage.write(Self.code) }
        model.preferences.copyAsMarkdown = true

        let text = await model.capture()
        #expect(text?.hasPrefix("```javascript\nfunction sum(arr) {") == true)
        #expect(text?.hasSuffix("}\n```") == true)
        #expect(pasteboard.string(forType: .string) == text)
        #expect(await model.capture(code: false)?.hasPrefix("```") == false) // Plain Mode stays plain
    }

    @Test func scrollCaptureCopiesTheWholeJoinedText() async throws {
        defer { pasteboard.releaseGlobally() }
        var page = "function sum(arr) {\n  let total = 0;\n  for (const x of arr) {"
        let model = try makeModel { try CodeImage.write(page) }
        model.startScrollCapture()
        await model.capture()
        page = "  for (const x of arr) {\n    total += x;\n  }\n  return total;\n}"
        let joined = await model.capture()
        #expect(joined == "function sum(arr) {\n  let total = 0;\n  for (const x of arr) {\n    total += x;\n  }\n  return total;\n}")
        #expect(pasteboard.string(forType: .string) == joined)
        model.finishScrollCapture()
        #expect(model.scrollCapture == nil)
    }

    @Test func linksOtherThanWebAddressesNeverOpen() {
        #expect(CaptureModel.firstLink(in: "see file:///etc/passwd or mailto:a@b.co") == nil)
        #expect(CaptureModel.firstLink(in: "x file:///tmp then http://example.org/a") == URL(string: "http://example.org/a"))
    }

    @Test func cancelledCaptureLeavesClipboardAlone() async throws {
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("before", forType: .string)
        let model = try makeModel { nil } // Esc in the overlay

        #expect(await model.capture() == nil)
        #expect(model.status == .idle)
        #expect(pasteboard.string(forType: .string) == "before")
    }

    @Test func missingPermissionShowsTheFixWithoutOpeningTheOverlay() async throws {
        let model = try makeModel(screenAccess: false) { throw OverlayOpened() }

        #expect(await model.capture() == nil)
        #expect(model.status == .needsPermission) // not .failed(OverlayOpened): the overlay never ran
    }

    @Test func secondCaptureWhileBusyIsIgnored() async throws {
        defer { pasteboard.releaseGlobally() }
        let screenshot = try CodeImage.write(Self.code)
        let model = try makeModel {
            try await Task.sleep(for: .milliseconds(300)) // the user is still dragging
            return screenshot
        }

        let first = Task { await model.capture() }
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.isBusy)
        #expect(await model.capture() == nil) // ignored, not a second overlay
        #expect(await first.value != nil)
    }

    @Test func readsImageOnClipboard() async throws {
        defer { pasteboard.releaseGlobally() }
        let screenshot = try CodeImage.write(Self.code)
        defer { try? FileManager.default.removeItem(at: screenshot) }
        pasteboard.clearContents()
        pasteboard.setData(try Data(contentsOf: screenshot), forType: .png)
        let model = try makeModel { nil }

        let text = await model.readClipboard()

        #expect(indents(text) == Self.indents)
        #expect(pasteboard.string(forType: .string) == text) // the image is replaced by its text
    }

    @Test func clipboardWithoutImageSaysWhatToCopy() async throws {
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("just text", forType: .string)
        let model = try makeModel { nil }

        #expect(await model.readClipboard() == nil)
        guard case .failed(let message) = model.status else {
            Issue.record("expected a failure, got \(model.status)")
            return
        }
        #expect(message.lowercased().contains("no image"))
        #expect(pasteboard.string(forType: .string) == "just text")
    }

    @Test func linksRouteToActionsAndRejectUnknownOnes() async throws {
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("just text", forType: .string)
        let model = try makeModel { throw OverlayOpened() }

        await model.open(try #require(URL(string: "squint://clipboard?mode=plain")))
        guard case .failed(let clipboardMessage) = model.status else {
            Issue.record("expected a failure")
            return
        }
        #expect(clipboardMessage.lowercased().contains("no image")) // reached the clipboard action, not capture

        await model.open(try #require(URL(string: "squint://format-disk")))
        guard case .failed(let unknownMessage) = model.status else {
            Issue.record("expected a failure")
            return
        }
        #expect(unknownMessage.contains("Unknown link"))
    }

    /// Regression: menus can't wrap, and a long message stretched the menu across the screen.
    @Test func menuMessagesStayShort() async throws {
        let model = try makeModel { throw OverlayOpened() }
        let longLink = "squint://" + String(repeating: "very-long-path/", count: 20)

        await model.open(try #require(URL(string: longLink)))

        guard case .failed(let message) = model.status else {
            Issue.record("expected a failure, got \(model.status)")
            return
        }
        #expect(message.count <= CaptureModel.menuMessageLimit)
        #expect(message.hasSuffix("…"))
    }

    @Test func carefulModeKeepsSquintsIndentation() async throws {
        defer { pasteboard.releaseGlobally() }
        var seen: Data?
        // The model reads every character right but indents with tabs, as models often do.
        let modelReading = Self.code.replacing("    ", with: "\t\t").replacing("  ", with: "\t")
        let model = try makeModel(readCarefully: { image in seen = image; return modelReading }) { try CodeImage.write(Self.code) }
        model.preferences.carefulMode = true

        let text = await model.capture()

        #expect(text == Self.code)
        #expect(seen?.starts(with: [0x89, 0x50, 0x4E, 0x47]) == true) // the capture's PNG, in memory
        #expect(model.status == .copied)
    }

    @Test func carefulModeFallsBackToSquintsReadingWithoutTheModel() async throws {
        defer { pasteboard.releaseGlobally() }
        let model = try makeModel { try CodeImage.write(Self.code) } // the stand-in reader: Ollama isn't running
        model.preferences.carefulMode = true

        let text = await model.capture()

        #expect(indents(text) == Self.indents) // Squint's own reading still reaches the clipboard
        #expect(pasteboard.string(forType: .string) == text)
        #expect(model.status == .failed(String(localized: "Careful Mode needs Ollama running")))
    }

    @Test func carefulModeLeavesPlainModeAlone() async throws {
        defer { pasteboard.releaseGlobally() }
        var asked = false
        let model = try makeModel(readCarefully: { _ in asked = true; return "" }) { try CodeImage.write(Self.code) }
        model.preferences.carefulMode = true

        #expect(await model.capture(code: false) != nil)
        #expect(!asked)
    }
}
