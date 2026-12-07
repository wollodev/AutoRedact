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

        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return TextLine(text: candidate.string, rect: flip(observation.boundingBox)) { range in
                (try? candidate.boundingBox(for: range)).map { flip($0.boundingBox) }
            }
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
