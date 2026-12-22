// Writes every reading Vision offers for each line of text, for bench/oracle.py: Code Mode's reading (language
// correction off), and up to 10 candidates per line with correction on. Vision returns alternatives only with correction
// on; with it off, every line has exactly one. `swift bench/Candidates.swift <images dir> <out.json>`
import Foundation
import ImageIO
import Vision

let args = CommandLine.arguments
guard args.count == 3 else { fatalError("usage: Candidates.swift <images dir> <out.json>") }
let images = URL(filePath: args[1])
var result: [String: [String: [[String: Any]]]] = [:]

for url in try FileManager.default.contentsOfDirectory(at: images, includingPropertiesForKeys: nil)
    where url.pathExtension == "png" {
    let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    var readings: [String: [[String: Any]]] = [:]
    for (name, correction) in [("off", false), ("on", true)] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate // as Recognizer.textRequest(code: true, ...), except correction
        request.usesLanguageCorrection = correction
        request.automaticallyDetectsLanguage = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        readings[name] = (request.results ?? []).map { observation in
            let box = observation.boundingBox
            return ["x": box.minX, "y": box.midY, "h": box.height,
                    "candidates": observation.topCandidates(10).map(\.string)]
        }
    }
    result[url.deletingPathExtension().lastPathComponent] = readings
}
let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
try data.write(to: URL(filePath: args[2]))
print("\(result.count) images -> \(args[2])")
