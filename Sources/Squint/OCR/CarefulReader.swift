import Foundation

/// Careful Mode: a vision-language model running on this Mac reads the capture too, and each of its lines takes the
/// indentation Squint measured from the pixels. On the benchmark that halved Squint's character errors, at about 10 s
/// per capture; see docs/04-evaluation.md, "A local AI model".
///
/// The model is served by Ollama. Squint only ever connects to it on this Mac (127.0.0.1), so the image still never
/// leaves the computer.
enum CarefulReader {
    static let model = "qwen3-vl:4b-instruct"
    private static let endpoint = URL(string: "http://127.0.0.1:11434/api/chat")!
    /// The benchmark's prompt for every model (bench/README.md), so Careful Mode reads the way it was measured.
    static let prompt = """
        Transcribe the code in this image exactly. Do not fix bugs, complete cut-off code, rename anything or reformat. \
        Preserve indentation with spaces exactly as displayed, and preserve blank lines. Do not include the editor's \
        line numbers. Output only the code, with no Markdown fences or explanation.
        """

    enum Failure: LocalizedError {
        case notRunning, modelMissing, noAnswer

        var errorDescription: String? {
            switch self {
            case .notRunning: String(localized: "Careful Mode needs Ollama running")
            case .modelMissing: String(localized: "Careful Mode needs: ollama pull \(CarefulReader.model)")
            case .noAnswer: String(localized: "The local model gave no answer")
            }
        }
    }

    /// The model's reading of a PNG, JPEG or TIFF image. Slow: seconds, not milliseconds.
    static func read(_ image: Data) async throws -> String {
        var request = URLRequest(url: endpoint, timeoutInterval: 180)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Chat(
            model: model, stream: false, think: false,
            messages: [.init(role: "user", content: prompt, images: [image.base64EncodedString()])],
            options: .init(temperature: 0, seed: 0, num_predict: 2048)))

        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where [.cannotConnectToHost, .cannotFindHost, .networkConnectionLost].contains(error.code) {
            throw Failure.notRunning
        }
        if (response as? HTTPURLResponse)?.statusCode == 404 { throw Failure.modelMissing } // Ollama: model not found
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw Failure.noAnswer }
        let text = unfenced(reply.message.content)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.noAnswer }
        return text
    }

    /// The model's text with Squint's indentation: every model line takes the leading whitespace of its matching line
    /// in Squint's reading. Lines are matched by their text without whitespace, so a blank line or a brace one side
    /// dropped doesn't shift the rest. A line with no close match keeps the model's own indentation.
    /// Swift port of bench/hybrid.py; similarity here is edit distance, where the Python used difflib's ratio.
    static func merged(model: String, squint: String) -> String {
        let modelLines = model.components(separatedBy: "\n"), squintLines = squint.components(separatedBy: "\n")
        let modelKeys = modelLines.map(squeezed), squintKeys = squintLines.map(squeezed)

        // Lines whose text agrees, in order (a longest common subsequence), anchor the match.
        let changes = modelKeys.difference(from: squintKeys)
        let removed = Set(changes.removals.map(offset)), inserted = Set(changes.insertions.map(offset))
        let anchors = Array(zip(modelLines.indices.filter { !inserted.contains($0) },
                                squintLines.indices.filter { !removed.contains($0) }))
        var match = Dictionary(uniqueKeysWithValues: anchors)

        // Between two anchors, a changed model line takes the most similar Squint line in the same gap.
        let bounds = [(-1, -1)] + anchors + [(modelLines.count, squintLines.count)]
        for (start, end) in zip(bounds, bounds.dropFirst()) {
            let squintGap = (start.1 + 1)..<end.1
            guard !squintGap.isEmpty else { continue }
            for i in (start.0 + 1)..<end.0 where !modelKeys[i].isEmpty {
                let best = squintGap.max { similarity(modelKeys[i], squintKeys[$0]) < similarity(modelKeys[i], squintKeys[$1]) }!
                if similarity(modelKeys[i], squintKeys[best]) >= 0.6 { match[i] = best }
            }
        }

        return modelLines.indices.map { i in
            guard let j = match[i], !modelKeys[i].isEmpty else { return modelLines[i] }
            return indentation(of: squintLines[j]) + modelLines[i].drop { $0 == " " || $0 == "\t" }
        }.joined(separator: "\n")
    }

    /// A Markdown fence around the whole answer is dropped; models add one despite the prompt.
    static func unfenced(_ text: String) -> String {
        var lines = text.trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        guard lines.count >= 2, lines.first!.hasPrefix("```"), lines.last!.trimmingCharacters(in: .whitespaces) == "```" else {
            return text.trimmingCharacters(in: .newlines)
        }
        lines.removeFirst()
        lines.removeLast()
        return lines.joined(separator: "\n")
    }

    private static func offset(_ change: CollectionDifference<String>.Change) -> Int {
        switch change {
        case .insert(let offset, _, _), .remove(let offset, _, _): offset
        }
    }

    private static func squeezed(_ line: String) -> String {
        line.filter { !$0.isWhitespace }
    }

    private static func indentation(of line: String) -> String {
        String(line.prefix { $0 == " " || $0 == "\t" })
    }

    /// 1 for the same text, 0 for nothing in common.
    private static func similarity(_ a: String, _ b: String) -> Double {
        let longest = max(a.count, b.count)
        return longest == 0 ? 1 : 1 - Double(Metrics.distance(a, b)) / Double(longest)
    }

    private struct Chat: Encodable {
        struct Message: Encodable { let role, content: String; let images: [String] }
        struct Options: Encodable { let temperature, seed, num_predict: Int }
        let model: String, stream: Bool, think: Bool, messages: [Message], options: Options
    }

    private struct Reply: Decodable {
        struct Message: Decodable { let content: String }
        let message: Message
    }
}
