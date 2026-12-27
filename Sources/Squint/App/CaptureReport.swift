import AppKit
import ImageIO
import UniformTypeIdentifiers

/// A bad capture saved for reporting: the screenshot, what Squint read, a copy for the user to correct, and a README.
/// Written only when the user asks, to a folder they pick. Nothing is sent anywhere.
enum CaptureReport {
    static let issueLink = "https://github.com/Dhruv-Sharma29/Squint/issues/new?template=bad-capture.md"

    /// The save panel's suggested folder name, such as "Squint report 2026-12-27 18.04".
    static func suggestedName(at date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm"
        return "Squint report \(formatter.string(from: date))"
    }

    /// Asks where to save the report. A menu bar app isn't the active app, so Squint comes to the front first, or the
    /// panel would open behind whatever app was in front.
    @MainActor static func chooseFolder(named name: String) -> URL? {
        NSApplication.shared.activate()
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = name
        panel.message = String(localized: "Saves the screenshot and what Squint read. Nothing is sent anywhere. Check the image for anything private before sharing it.")
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Writes the report into `folder`, creating it if needed. An existing folder is added to, never emptied.
    static func write(_ capture: CaptureModel.LastCapture, language: String?, to folder: URL) throws {
        let image = "capture.\(fileExtension(of: capture.image))" // a clipboard image may be a JPEG or TIFF
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try capture.image.write(to: folder.appending(path: image))
        try capture.text.write(to: folder.appending(path: "squint.txt"), atomically: true, encoding: .utf8)
        try capture.text.write(to: folder.appending(path: "correct.txt"), atomically: true, encoding: .utf8)
        try readme(capture, image: image, language: language).write(to: folder.appending(path: "README.txt"), atomically: true, encoding: .utf8)
    }

    private static func fileExtension(of image: Data) -> String {
        CGImageSourceCreateWithData(image as CFData, nil).flatMap(CGImageSourceGetType)
            .flatMap { UTType($0 as String)?.preferredFilenameExtension } ?? "png"
    }

    private static func readme(_ capture: CaptureModel.LastCapture, image: String, language: String?) -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development build"
        return """
            Squint capture report

            This folder holds one capture, saved with Report Last Capture:

              \(image)   the screenshot Squint read
              squint.txt    what Squint read from it
              correct.txt   a copy of squint.txt: edit it to match what was on screen

            To report it, first check \(image) for anything private. Then zip this folder and attach it to a new issue:
            \(issueLink)

            Nothing has been sent anywhere. Sharing this folder is up to you.

            Squint: \(version)
            macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
            Code Mode: \(capture.codeMode ? "on" : "off")
            Plain Mode language: \(language ?? "detected automatically")

            """
    }
}
