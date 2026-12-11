import CoreGraphics
import Foundation
import CoreML
import Vision

public enum TextRecognizer {
    /// Runs on-device OCR and returns the recognized lines with top-left normalized boxes.
    public static func recognize(_ image: CGImage) throws -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = Vocabulary.ocrLanguages
        request.usesLanguageCorrection = true
        #if os(macOS) || targetEnvironment(simulator)
        avoidNeuralEngine(request)
        #endif
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])

        let ink = InkMap(image)
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return line(candidate.string, rect: flip(observation.boundingBox), ink: ink) { range in
                (try? candidate.boundingBox(for: range)).map { flip($0.boundingBox) }
            }
        }
    }

    /// A line whose boxes are fitted to the ink on the page.
    ///
    /// `roughBox` is where text recognition sees a part of the line. That is good from left to right
    /// and rough from top to bottom. So every word is measured once against the ink (see `InkMap`),
    /// and the box of a part of the line is put together from the words it touches.
    static func line(_ text: String, rect: CGRect, ink: InkMap?, roughBox: @escaping (Range<String.Index>) -> CGRect?) -> TextLine {
        guard let ink else { return TextLine(text: text, rect: rect, boxProvider: roughBox) }
        let words = TextLine.pieces(of: text)
        let wordBoxes = words.map { roughBox($0).map(ink.tightened) }
        return TextLine(text: text, rect: rect) { range in
            guard let rough = roughBox(range) else { return nil }
            var fitted: CGRect?
            var coversWholeWords = true
            for (word, box) in zip(words, wordBoxes) where word.overlaps(range) {
                guard let box else { return rough }
                fitted = fitted?.union(box) ?? box
                if word.lowerBound < range.lowerBound || word.upperBound > range.upperBound { coversWholeWords = false }
            }
            guard let fitted else { return rough }
            if coversWholeWords { return fitted }
            // Part of a word, as in "Müller" of "Müller,": as high as the word, as wide as text recognition says.
            let minX = max(rough.minX, fitted.minX), maxX = min(rough.maxX, fitted.maxX)
            guard maxX > minX else { return rough }
            return CGRect(x: minX, y: fitted.minY, width: maxX - minX, height: fitted.height)
        }
    }

    /// Runs the request on the GPU or CPU. Using the Neural Engine requires a one-time model compilation
    /// by a system service for every new app, which can take very long or hang and would block the first scan.
    static func avoidNeuralEngine(_ request: VNRequest) {
        guard let stages = try? request.supportedComputeStageDevices else { return }
        for (stage, devices) in stages {
            let usable = devices.filter { if case .neuralEngine = $0 { return false } else { return true } }
            let gpu = usable.first { if case .gpu = $0 { return true } else { return false } }
            #if targetEnvironment(simulator)
            // The simulator has no usable graphics processor for these models either.
            let cpu = usable.first { if case .cpu = $0 { return true } else { return false } }
            if let device = cpu ?? usable.first { request.setComputeDevice(device, for: stage) }
            #else
            if let device = gpu ?? usable.first { request.setComputeDevice(device, for: stage) }
            #endif
        }
    }

    /// Vision uses a bottom-left origin; the app uses top-left.
    static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
    }
}
