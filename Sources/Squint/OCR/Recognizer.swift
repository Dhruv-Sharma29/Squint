import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Apple Vision OCR plus a code-aware layout pass. Vision drops leading whitespace,
/// blank lines and lone closing brackets, and code needs all three.
enum Recognizer {
    /// Vision language codes this Mac can recognize, for the Plain Mode language setting.
    static let supportedLanguages: [String] = (try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? []

    /// Vision's `perform` blocks its thread while Vision's own work runs on Swift's cooperative thread pool. Called from
    /// that pool with as many images at once as it has threads (one per core: three on a CI runner), every thread
    /// blocks and nothing is left to run Vision's work. So images are recognized one at a time on this queue, and
    /// callers wait without holding a pool thread.
    private static let vision = DispatchQueue(label: "Squint.Recognizer", qos: .userInitiated)

    /// - Parameter language: Plain Mode only; a Vision language code, or nil to detect the language automatically.
    /// - Parameter alsoTry: Plain Mode with automatic detection: a language to read in as well when the reading isn't
    ///   fully confident, keeping the more confident one. By default, the first non-English language this Mac prefers.
    static func text(at url: URL, code: Bool, language: String? = nil, alsoTry: String? = Recognizer.preferredAlternative) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            vision.async { continuation.resume(with: Result { try recognize(url, code: code, language: language, alsoTry: alsoTry) }) }
        }
    }

    /// The first language in System Settings › Language & Region that Vision reads, other than English (`hi-IN` for
    /// someone who reads Hindi). Detection picks English for a line that's mostly English words and drops the rest:
    /// on rendered Hindi–English lines, reading in Hindi as well and keeping the more confident result cut errors on
    /// mixed lines from 10% to 3%, with Devanagari and Hinglish lines still exact.
    static let preferredAlternative: String? = Locale.preferredLanguages.lazy.compactMap { preferred -> String? in
        let base = preferred.split(separator: "-").first.map(String.init) ?? preferred
        guard base != "en" else { return nil }
        return supportedLanguages.first { $0 == preferred } ?? supportedLanguages.first { $0.hasPrefix(base + "-") || $0 == base }
    }.first

    private static func recognize(_ url: URL, code: Bool, language: String?, alsoTry: String?) throws -> String {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            throw CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: url.path(percentEncoded: false)])
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: url.path(percentEncoded: false)]) }

        let request = textRequest(code: code, language: language)
        let barcodes = VNDetectBarcodesRequest()
        try VNImageRequestHandler(cgImage: image).perform([request, barcodes])

        // ponytail: a QR code or barcode in the selection wins over its text; mixed selections lose the text.
        let payloads = (barcodes.results ?? []).compactMap(\.payloadStringValue)
        if !payloads.isEmpty { return payloads.joined(separator: "\n") }

        var observations = request.results ?? []
        if !code, language == nil, let alsoTry, confidence(observations) < 1 {
            let again = textRequest(code: false, language: alsoTry)
            try VNImageRequestHandler(cgImage: image).perform([again])
            if confidence(again.results ?? []) > confidence(observations) { observations = again.results ?? [] }
        }
        let ink = InkMap(image)
        let size = CGSize(width: image.width, height: image.height)
        let emoji = ink.map { EmojiFinder.find(in: $0, letters: { letterBoxes(observations, imageSize: size) }) } ?? []
        // Vision skips emoji or misreads them, and can drop the text after one. With `#` drawn in their place it reads
        // whole lines, and `restoring` puts the emoji back.
        if !emoji.isEmpty, let marked = EmojiFinder.marking(emoji, in: image) {
            let again = textRequest(code: code, language: language)
            try VNImageRequestHandler(cgImage: marked).perform([again])
            observations = again.results ?? []
        }

        var restored: Set<Int> = []
        var boxes = observations.flatMap { observation -> [TextBox] in
            guard let candidate = observation.topCandidates(1).first, !candidate.string.isEmpty else { return [] }
            guard !emoji.isEmpty else { return splittingLeadingNumber(candidate, text: candidate.string, rect: observation.boundingBox) }
            let (text, used) = EmojiFinder.restoring(emoji, in: candidate, line: observation.boundingBox, imageSize: size)
            restored.formUnion(used)
            return splittingLeadingNumber(candidate, text: text, rect: observation.boundingBox)
        }
        // Emoji whose placeholder Vision didn't read, such as a line of nothing but emoji, go in by position.
        boxes += emoji.indices.filter { !restored.contains($0) }.map { index in
            let rect = emoji[index].rect
            return TextBox(text: emoji[index].emoji, rect: CGRect(x: rect.minX / size.width, y: 1 - rect.maxY / size.height,
                                                                  width: rect.width / size.width, height: rect.height / size.height))
        }

        if code, let ink {
            // Runs of spaces Vision collapsed, from the gaps in the pixels (monospaced code only).
            let long = boxes.filter { $0.text.count >= 4 }
            let charWidth = median((long.isEmpty ? boxes : long).map { $0.rect.width / Double($0.text.count) })
            boxes = boxes.map { TextBox(text: Spacing.restoringRuns($0.text, rect: $0.rect, ink: ink, charWidth: charWidth), rect: $0.rect) }
            boxes = boxes.map { droppingLeadingIcon($0, ink: ink, charWidth: charWidth) }
        }
        let rows = group(boxes)
        guard code else { return rows.map { $0.map(\.text).joined(separator: " ") }.joined(separator: "\n") }
        // Line spacing comes from every row, line numbers included: once the gutter is removed, rows that held only a
        // number are gone, and spacing measured from what's left would double and hide the gaps.
        let pitch = linePitch(rows)
        let (codeRows, gutterEnd) = removingLineNumbers(rows, inkBetween: ink.map { ink in
            { midY, halfHeight, from, to in (ink.leftEdge(midY: midY, halfHeight: halfHeight, from: from) ?? 1) < to }
        })
        let rendered = render(slots(codeRows, ink: ink, scanFrom: gutterEnd, pitch: pitch))
        return ParseRepair.repairing(rendered, language: CodeLanguage.detect(rendered.components(separatedBy: "\n")))
    }

    /// Spells words one letter away from a custom word the way the word list does (`Flaxmers` → `Flaxmere`). Vision's own
    /// `customWords` made no difference in testing, with or without language correction. Only words of four or more
    /// letters are corrected, and a word that already matches one on the list, ignoring case, is left alone.
    static func applyingCustomWords(_ text: String, words: [String]) -> String {
        let words = words.filter { $0.count >= 4 }
        guard !words.isEmpty else { return text }
        return text.replacing(/[\p{L}\p{N}_]{4,}/) { match in
            let token = String(match.output)
            guard !words.contains(where: { $0.caseInsensitiveCompare(token) == .orderedSame }),
                  let word = words.first(where: { Metrics.distance($0.lowercased(), token.lowercased()) == 1 })
            else { return token }
            return word
        }
    }

    /// Vision's confidence in a reading, averaged over its characters.
    private static func confidence(_ observations: [VNRecognizedTextObservation]) -> Double {
        let candidates = observations.compactMap { $0.topCandidates(1).first }
        let characters = candidates.map(\.string.count).reduce(0, +)
        guard characters > 0 else { return 0 }
        return candidates.map { Double($0.confidence) * Double($0.string.count) }.reduce(0, +) / Double(characters)
    }

    private static func textRequest(code: Bool, language: String?) -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = !code // English autocorrect mangles identifiers and symbols
        if !code, let language {
            request.recognitionLanguages = [language]
        } else {
            request.automaticallyDetectsLanguage = !code // helps prose in other languages; code is mostly ASCII
        }
        return request
    }

    /// Boxes of the letters and digits Vision read, in pixels with the origin top-left.
    private static func letterBoxes(_ observations: [VNRecognizedTextObservation], imageSize size: CGSize) -> [CGRect] {
        observations.flatMap { observation -> [CGRect] in
            guard let candidate = observation.topCandidates(1).first else { return [] }
            let text = candidate.string
            return text.indices.filter { text[$0].isLetter || text[$0].isNumber }.compactMap { index in
                guard let box = try? candidate.boundingBox(for: index..<text.index(after: index))?.boundingBox else { return nil }
                return CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height)
            }
        }
    }

    /// Removes an editor's line-number gutter: at least two right-aligned, increasing integers at the far left, with all
    /// the code starting clearly to their right. Vision often skips lone digits, so most rows may have no readable number;
    /// the empty column is the stronger evidence. Returns the remaining rows and the gutter's right edge (0 without a
    /// gutter), so ink is only searched to its right.
    /// `inkBetween(midY, halfHeight, from, to)` says whether the image has ink in that band between two x positions.
    static func removingLineNumbers(_ rows: [[TextBox]], inkBetween: ((Double, Double, Double, Double) -> Bool)? = nil)
        -> (rows: [[TextBox]], gutterEnd: Double) {
        let numbered = rows.compactMap { row in row.first.flatMap { Int($0.text) }.map { (value: $0, box: row[0]) } }
        let increasing = zip(numbered, numbered.dropFirst()).count { $0.value < $1.value }
        let height = median(rows.flatMap { $0 }.map { Double($0.rect.height) })
        let ends = numbered.map { Double($0.box.rect.maxX) }
        let long = rows.joined().filter { $0.text.count >= 4 }
        let charWidth = long.isEmpty ? height : median(long.map { Double($0.rect.width) / Double($0.text.count) })
        // Editors draw every line number but the current line's dimly, and Vision may read only that one. It still
        // counts when most other rows have ink in its column: the numbers Vision didn't read.
        let unreadNumbersShow: Bool = {
            guard numbered.count == 1, let inkBetween, let number = numbered.first?.box else { return false }
            let others = rows.filter { $0.first?.rect != number.rect }
            guard others.count >= 2 else { return false }
            let hits = others.count { row in
                inkBetween(row.map { Double($0.rect.midY) }.reduce(0, +) / Double(row.count), height / 2,
                           Double(number.rect.minX) - charWidth / 2, Double(number.rect.maxX) + charWidth / 2)
            }
            return Double(hits) >= 0.5 * Double(others.count)
        }()
        guard numbered.count >= 2 || unreadNumbersShow, Double(increasing) >= 0.8 * Double(numbered.count - 1),
              let gutterEnd = ends.max(), let first = ends.min(), gutterEnd - first < height // right-aligned column
        else { return (rows, 0) }

        // A row's leading box inside the gutter: a line number, or one Vision misread (such as "l7"). A misread number
        // Vision merged with the code ("lO  return x") is cut off the front of the box.
        func inGutter(_ box: TextBox) -> Bool { Double(box.rect.maxX) <= gutterEnd + height / 2 && box.text.count <= 4 }
        let code = rows.map { row -> [TextBox] in
            guard let lead = row.first else { return row }
            if inGutter(lead) { return Array(row.dropFirst()) }
            if Double(lead.rect.minX) < gutterEnd, let rest = droppingMergedNumber(lead) { return [rest] + row.dropFirst() }
            return row
        }
        // The code must start clearly right of the gutter. If more than a few rows start at the number column, the
        // numbers are part of the code (a few may be misreads Vision merged beyond recognition). "At" means within half
        // a line height and one and a half characters: editors leave a few characters between numbers and code, and a
        // short snippet in a tight gutter (VS Code) used to keep its line numbers.
        let atMargin = code.count { row in row.first.map { Double($0.rect.minX) - gutterEnd <= min(height / 2, charWidth * 1.5) } ?? false }
        guard Double(atMargin) <= 0.2 * Double(code.count) else { return (rows, 0) }
        return (code.filter { !$0.isEmpty }, gutterEnd)
    }

    /// VS Code's code-action lightbulb, drawn at the start of a line, is read as a letter glued to the code after it
    /// (`Qif (`, `Otry {`), and the box then starts at the lightbulb, so the line also loses its indentation. When the
    /// box's text has no space after its first character but the pixels there are a saturated yellow shape wider than a
    /// character, that character is dropped and the box starts at the code. Found on real VS Code screenshots
    /// (bench/data-real-dev).
    static func droppingLeadingIcon(_ box: TextBox, ink: InkMap, charWidth: Double) -> TextBox {
        let text = box.text
        guard text.count >= 2, !text.first!.isWhitespace, !text.dropFirst().first!.isWhitespace,
              let start = ink.afterIcon(midY: box.rect.midY, halfHeight: box.rect.height / 2,
                                        from: box.rect.minX - charWidth * 0.3, wider: charWidth * 1.2),
              start < box.rect.maxX
        else { return box }
        return TextBox(text: String(text.dropFirst()),
                       rect: CGRect(x: start, y: box.rect.minY, width: box.rect.maxX - start, height: box.rect.height))
    }

    /// The box without a leading line-number-like token ("12", "l7", "1O") and the spaces after it. Its new left edge
    /// assumes monospaced text.
    private static func droppingMergedNumber(_ box: TextBox) -> TextBox? {
        guard let match = box.text.firstMatch(of: /^[0-9lIOSB]{1,4}\s+(?=\S)/), match.0.contains(where: \.isNumber) else { return nil }
        let fraction = Double(box.text.distance(from: box.text.startIndex, to: match.range.upperBound)) / Double(box.text.count)
        let rect = CGRect(x: box.rect.minX + box.rect.width * fraction, y: box.rect.minY,
                          width: box.rect.width * (1 - fraction), height: box.rect.height)
        return TextBox(text: String(box.text[match.range.upperBound...]), rect: rect)
    }

    /// Vision sometimes merges a line number with the code after it ("12  return x"). Split it off, using the
    /// candidate's own character geometry, so gutter detection sees it. Without a gutter the pieces rejoin as before.
    // Measured dead end: splitting every word this way to rebuild spacing from on-screen gaps raised the dev-set
    // character error rate from 4.1% to 12.5%; Vision's word boxes in accurate mode are too approximate for that.
    /// `text` is the candidate's string with any emoji restored; a line number comes before any emoji, so the two agree
    /// up to the split.
    private static func splittingLeadingNumber(_ candidate: VNRecognizedText, text: String, rect: CGRect) -> [TextBox] {
        let read = candidate.string
        guard let match = text.firstMatch(of: /^(\d{1,4})\s+(?=\S)/),
              case let split = text.distance(from: text.startIndex, to: match.range.upperBound),
              case let digits = match.1.count,
              let numberRect = try? candidate.boundingBox(for: read.startIndex..<read.index(read.startIndex, offsetBy: digits))?.boundingBox,
              let restRect = try? candidate.boundingBox(for: read.index(read.startIndex, offsetBy: split)..<read.endIndex)?.boundingBox
        else { return [TextBox(text: text, rect: rect)] }
        return [TextBox(text: String(match.1), rect: numberRect), TextBox(text: String(text[match.range.upperBound...]), rect: restRect)]
    }

    /// Left edges -> indent columns, snapped to the smallest indent step seen.
    // ponytail: assumes monospace + one indent unit; continuation lines aligned to "(" get snapped. Revisit when eval shows it.
    static func indents(_ lefts: [Double], charWidth: Double) -> [Int] {
        guard let base = lefts.min(), charWidth > 0 else { return lefts.map { _ in 0 } }
        let columns = lefts.map { Int((($0 - base) / charWidth).rounded()) }
        let unit = columns.filter { $0 > 0 }.min() ?? 1
        return columns.map { Int((Double($0) / Double(unit)).rounded()) * unit }
    }

    /// An open bracket while rendering: which, the indent of the line it's on, the closers of brackets opened just
    /// before it on that line, which close with it (`})` for `forEach((x) => {`), and whether it's a `{` on a line of
    /// its own (Allman style, where no `}` shares a line with the `else` after it).
    private struct Opener {
        let bracket: Character
        let indent: Int
        var then = ""
        var alone = false
    }

    /// Slots -> text. Repairs `{` misread as `1`/`I`/`l`/`|` before an indented block, and fills rows Vision
    /// skipped: with a lone `{` after a header without one, with the closer for the innermost open bracket, or with a
    /// Python docstring's lone `"""`.
    /// Brackets inside strings and comments aren't counted.
    static func render(_ slots: [Slot]) -> String {
        let pairs: [Character: Character] = ["{": "}", "(": ")", "[": "]"]
        let language = CodeLanguage.detect(slots.compactMap { if case .text(_, let text) = $0 { text } else { nil } })
        var open: [Opener] = []
        let leftmostText = slots.compactMap { if case .text(let indent, _) = $0 { indent } else { nil } }.min() ?? 0
        var lines: [String] = []
        var inDocstring = false
        var docstringIndent = 0 // where the open docstring's `"""` is
        var previousText: String?
        for (index, slot) in slots.enumerated() {
            switch slot {
            case .blank:
                lines.append("")
            case .ink(let indent):
                let padding = String(repeating: " ", count: indent)
                let opensDocstring = open.isEmpty && previousText?.wholeMatch(of: /\s*(async\s+)?(def|class)\b.*:\s*/) != nil
                if inDocstring, indent < docstringIndent {
                    // A docstring closes no further left than it opens: this row is a blank line inside it.
                    lines.append("")
                } else if inDocstring || opensDocstring {
                    lines.append(padding + "\"\"\"")
                    docstringIndent = indent
                    inDocstring.toggle()
                } else if let column = braceLineColumn(at: index, slots, previousText: previousText, language: language) {
                    // A `{` on its own line, Allman or GNU style, which Vision skips more often than not.
                    lines.append(String(repeating: " ", count: column) + "{")
                    open.append(Opener(bracket: "{", indent: column, alone: true))
                } else if let opener = open.popLast(), let closer = pairs[opener.bracket] {
                    // The closer for the innermost open bracket, lined up with the line that opened it. Measured ink
                    // tends to sit too far right, and a misread opener can leave the wrong one open: the smaller wins.
                    let column = language == .braces ? min(opener.indent, indent) : indent
                    lines.append(String(repeating: " ", count: column) + String(closer) + opener.then)
                } else if language == .braces, indent < leftmostText {
                    // Nothing open explains it, but it's left of all the text: the end of a block that opened before
                    // the capture (scroll capture's later parts). A lone glyph Vision skipped in brace code is a `}`.
                    lines.append(padding + "}")
                } else {
                    lines.append("")
                }
            case .text(var indent, var text):
                let opensBlock = slots[(index + 1)...].lazy.compactMap(\.indent).first.map { $0 > indent } ?? false
                let opensDocstring = open.isEmpty && previousText?.wholeMatch(of: /\s*(async\s+)?(def|class)\b.*:\s*/) != nil
                // Python: a lone docstring `"""` that Vision read as junk marks.
                if language == .python, inDocstring || opensDocstring, CodeRepairs.isMisreadDocstringQuote(text) {
                    text = "\"\"\""
                }
                // A shell function's `()` read as `O`, `0` or `•`, before a `{` on its own line.
                if let match = text.wholeMatch(of: /([\w.:@-]+?\s*)[O0•]/), slots.indices.contains(index + 1), mayBeLoneBrace(slots[index + 1]),
                   braceLineColumn(at: index + 1, slots, previousText: match.1 + "()", language: language) != nil {
                    text = match.1 + "()"
                }
                if opensBlock, let last = text.last, "1Il|fti".contains(last) || (language == .braces && last == "("), text.dropLast().hasSuffix(" ") {
                    text = text.dropLast() + "{"
                }
                // A `{` on its own line read as `1`, `I`, `l` or `|`.
                if text != "{", mayBeLoneBrace(slot), let column = braceLineColumn(at: index, slots, previousText: previousText, language: language) {
                    (indent, text) = (column, "{")
                }
                if language == .braces, !inDocstring {
                    // `=> {` read as `=>` or `>`, with the block on the next line.
                    if opensBlock, let arrow = text.firstMatch(of: /\)\s=?>$/) { text.replaceSubrange(arrow.range, with: ") => {") }
                    // `} catch {` and `} else {` read without their `}`. Whether a block follows is judged from the
                    // `}`'s own indent, the opener's, not Vision's.
                    if let top = open.last, top.bracket == "{", !top.alone, text.firstMatch(of: /^(catch|else|finally)\b/) != nil {
                        text = "} " + text
                        let next = slots[(index + 1)...].lazy.compactMap(\.indent).first
                        if let next, next > top.indent, !text.hasSuffix("{") { text += " {" }
                    }
                }
                // A lone `}` misread as `8`, `)` or `]` while the innermost open bracket is a brace.
                if open.last?.bracket == "{", ["8", ")", "]"].contains(text) {
                    text = "}"
                }
                text = repairingCodeMisreads(repairingSquareBrackets(text))
                if !inDocstring { text = CodeRepairs.repairing(text, language: language) }
                // In brace code, a line that starts with the `}` for the innermost `{` lines up with the line that opened it
                // (Vision's indent for a lone `}` is often off), and a lone `}` gets the closers that close with it (`})`).
                // Not Python's `)` or `]`: hanging indents put them elsewhere, and Vision reads them in place.
                if text.first == "}", let top = open.last, top.bracket == "{", language == .braces {
                    indent = top.indent
                    if text == "}" { text += top.then }
                }
                let code = inDocstring ? "" : CodeRepairs.code(of: text, language: language)
                var floor = open.count
                for character in code {
                    if pairs[character] != nil {
                        open.append(Opener(bracket: character, indent: indent, alone: text == "{"))
                    } else if let top = open.last, pairs[top.bracket] == character {
                        open.removeLast()
                        floor = min(floor, open.count)
                    }
                }
                // A `(` or `[` left open mid-line is most likely a misread closer. Keep `{` and a trailing opener (a
                // multi-line call or literal), so one misread can't change which closers get restored. A `(` or `[`
                // just before a trailing `{` in a callback or argument (`forEach((x) => {`, `foo({`) closes with it.
                let trailing = text.last { !$0.isWhitespace }
                let opened = Array(open[floor...])
                open.removeSubrange(floor...)
                for (offset, opener) in opened.enumerated() {
                    if opener.bracket == "{" || (offset == opened.count - 1 && opener.bracket == trailing) {
                        var kept = opener
                        if offset == opened.count - 1, opener.bracket == "{", trailing == "{", language == .braces,
                           code.contains(/=>|function|\(\{|\[\{/) {
                            kept.then = String(opened[..<offset].reversed().filter { $0.bracket != "{" }.compactMap { pairs[$0.bracket] })
                        }
                        open.append(kept)
                    }
                }
                if text.ranges(of: "\"\"\"").count % 2 == 1 {
                    if !inDocstring { docstringIndent = indent }
                    inDocstring.toggle()
                }
                previousText = text
                lines.append(String(repeating: " ", count: indent) + text)
            }
        }
        while lines.last?.isEmpty == true { lines.removeLast() }
        return lines.joined(separator: "\n")
    }

    /// Ink Vision skipped, or a lone `{` it read, or misread as `1`, `I`, `l` or `|`.
    private static func mayBeLoneBrace(_ slot: Slot) -> Bool {
        switch slot {
        case .ink: true
        case .text(_, let text): ["{", "1", "I", "l", "|"].contains(text)
        case .blank: false
        }
    }

    /// The column of the `{` on its own line that the row at `index` is, or nil if it isn't one. It is when it comes right
    /// after a header without its `{` (in brace code, a signature, control statement or type declaration; in any code, a
    /// shell function's `name()`) and the next row, preprocessor lines aside, is indented deeper: that rules out a closer
    /// after a call (`use(x)`, then `})`). Within a column of the header it lines up with it (Allman style; measured ink
    /// sits a little right); further right it stays where it is (GNU style).
    private static func braceLineColumn(at index: Int, _ slots: [Slot], previousText: String?, language: CodeLanguage) -> Int? {
        guard index > 0, case .text(let headerIndent, _) = slots[index - 1], let header = previousText,
              let indent = slots[index].indent,
              let next = slots[(index + 1)...].lazy.compactMap({ slot -> Int? in
                  if case .text(_, let text) = slot, text.hasPrefix("#") { nil } else { slot.indent }
              }).first, next > indent
        else { return nil }
        let line = header.trimmingCharacters(in: .whitespaces)
        let isHeader = line.wholeMatch(of: /function\s+[\w.:@-]+(\s*\(\s*\))?|[\w.:@-]+\s*\(\s*\)/) != nil
            || language == .braces && (line.wholeMatch(of: /.*\)(\s*(const|override|final|noexcept))*(\s*throws\s+[\w.]+(\s*,\s*[\w.]+)*)?/) != nil
                || line.wholeMatch(of: /else|do|try/) != nil
                || line.wholeMatch(of: /(.*\s)?(class|struct|enum|union|interface|namespace)\s[^;{}]*/) != nil)
        guard isHeader else { return nil }
        return abs(indent - headerIndent) <= 1 ? headerIndent : indent
    }

    /// Vision often reads `]` as `l`. While a line has more `[` than `]`, `[name` followed by `l` and then
    /// `;`, `.`, `)`, `,`, a space or the line end becomes `[name]`.
    static func repairingSquareBrackets(_ line: String) -> String {
        var line = line
        while line.count(where: { $0 == "[" }) > line.count(where: { $0 == "]" }),
              let match = line.firstMatch(of: /\[(\w*?)l(?=[;.),\s]|$)/) {
            line.replaceSubrange(match.range, with: "[\(match.1)]")
        }
        return line
    }

    /// Misreads that only one reading of code explains:
    /// - a string quoted with `'` that contains `${` is a template literal, whose backticks Vision reads as `'`;
    /// - `|l`, `l|`, `|I` or `I|` between spaces is `||`.
    static func repairingCodeMisreads(_ line: String) -> String {
        line.replacing(/'([^'`]*\$\{[^'`]*)'/) { "`\($0.1)`" }
            .replacing(/\ (?:\|[lI]|[lI]\|)\ /, with: " || ")
    }

    /// Groups boxes into visual rows, top to bottom (Vision's origin is bottom-left).
    private static func group(_ boxes: [TextBox]) -> [[TextBox]] {
        var rows: [[TextBox]] = []
        for box in boxes.sorted(by: { $0.rect.midY > $1.rect.midY }) {
            if let first = rows.last?.first, abs(first.rect.midY - box.rect.midY) < min(first.rect.height, box.rect.height) / 2 {
                rows[rows.count - 1].append(box)
            } else {
                rows.append([box])
            }
        }
        return rows.map { $0.sorted { $0.rect.minX < $1.rect.minX } }
    }

    /// Lays rows on a line grid: gaps become blank rows, or `.ink` rows when pixels show a glyph Vision skipped.
    /// The distance between consecutive lines: the median gap between rows.
    /// The median gap between rows. With only one or two gaps the median is the larger, which hid a skipped line between
    /// rows one and two lines apart, so small captures take the smallest gap not below 0.8 of a row's height.
    /// Where lines Vision skipped (lone braces, blank lines) leave most gaps two lines high, the median is two lines too:
    /// a gap of about half of it between two rows of real text, when half is still no less than 0.8 of a row's height,
    /// gives the real spacing. A stray glyph read as a row of its own (an underscore as `—`) sits between lines.
    // Measured: the smallest gap for every capture made five development images worse.
    static func linePitch(_ rows: [[TextBox]]) -> Double {
        let mids = rows.map { Double($0[0].rect.midY) }
        let gaps = zip(mids, mids.dropFirst()).map { $0 - $1 }
        let height = median(rows.flatMap { $0 }.map { Double($0.rect.height) })
        let pitch = gaps.count <= 2 ? gaps.filter { $0 >= 0.8 * height }.min() ?? median(gaps) : median(gaps)
        let real = rows.map { $0.map(\.text).joined().count > 1 }
        let halved = pitch / 2 >= 0.8 * height
            && gaps.indices.contains { real[$0] && real[$0 + 1] && abs(gaps[$0] - pitch / 2) < 0.15 * pitch }
        return halved ? pitch / 2 : pitch
    }

    private static func slots(_ rows: [[TextBox]], ink: InkMap?, scanFrom: Double, pitch: Double) -> [Slot] {
        let all = rows.flatMap { $0 }
        let long = all.filter { $0.text.count >= 4 }
        let charWidth = median((long.isEmpty ? all : long).map { $0.rect.width / Double($0.text.count) })
        let mids = rows.map { Double($0[0].rect.midY) }
        let band = median(all.map { Double($0.rect.height) }) * 0.4

        // left == nil means an empty row; text == nil with a left edge means unread ink.
        var items: [(text: String?, left: Double?)] = []
        for (index, row) in rows.enumerated() {
            if index > 0, pitch > 0 {
                let missing = max(0, Int(((mids[index - 1] - mids[index]) / pitch).rounded()) - 1)
                for step in 0..<missing {
                    items.append((nil, ink?.leftEdge(midY: mids[index - 1] - Double(step + 1) * pitch, halfHeight: band, from: scanFrom)))
                }
            }
            items.append((join(row, charWidth: charWidth), row[0].rect.minX))
        }
        // Closing brackets after the last recognized row.
        if pitch > 0, var y = mids.last.map({ $0 - pitch }) {
            while y - band > 0, let left = ink?.leftEdge(midY: y, halfHeight: band, from: scanFrom) {
                items.append((nil, left))
                y -= pitch
            }
        }

        var columns = indents(items.compactMap(\.left), charWidth: charWidth).makeIterator()
        return items.map { item in
            guard item.left != nil, let indent = columns.next() else { return .blank }
            return item.text.map { .text(indent: indent, $0) } ?? .ink(indent: indent)
        }
    }

    /// Joins boxes on one row, keeping the original column gaps.
    private static func join(_ row: [TextBox], charWidth: Double) -> String {
        var line = row[0].text
        for (left, right) in zip(row, row.dropFirst()) {
            let gap = charWidth > 0 ? Int(((right.rect.minX - left.rect.maxX) / charWidth).rounded()) : 1
            line += String(repeating: " ", count: max(1, gap)) + right.text
        }
        return line
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
    }
}
