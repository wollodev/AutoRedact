import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Asks the language model built into the system (Apple Intelligence) for the names of people in a text.
///
/// Only the model that runs on this device is used, never one of Apple's cloud models. Where it is
/// missing, switched off or still downloading, detection works without it.
public enum SystemNameModel {
    /// Whether the model can be used on this device right now.
    public static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    /// The names of people in the text, as the model wrote them down. Nil when the model is not
    /// available, fails or takes too long.
    public static func names(in text: String) async -> [String]? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            return await firstResult(within: secondsPerPage) { await askModel(for: text) }
        }
        #endif
        return nil
    }

    /// A page of a bill takes a second or two. Much longer means the model is stuck or still loading.
    private static let secondsPerPage = 15.0
    /// Enough for some thirty names. Without a limit the model sometimes repeats itself endlessly.
    private static let maximumResponseTokens = 400
    /// The model reads about 4,000 tokens at once, including its answer. Longer pages are asked in parts.
    private static let charactersPerRequest = 3500

    #if canImport(FoundationModels)
    @available(macOS 26.0, iOS 26.0, *)
    @Generable
    struct PersonNames {
        @Guide(description: "The full names of private persons, copied exactly as written. Leave out companies, shops and organisations, even when they are named after a person, and towns, streets, products and job titles.")
        var names: [String]
    }

    @available(macOS 26.0, iOS 26.0, *)
    private static func askModel(for text: String) async -> [String]? {
        var names: [String] = []
        var hasAnswer = false
        for part in parts(of: text) {
            var answers = [await answer(for: part)]
            // The model's safety filter sometimes rejects harmless text. Half of it usually passes.
            if answers[0] == nil {
                answers = []
                for half in halves(of: part) { answers.append(await answer(for: half)) }
            }
            for answer in answers.compactMap({ $0 }) {
                names += answer
                hasAnswer = true
            }
        }
        return hasAnswer ? names : nil
    }

    @available(macOS 26.0, iOS 26.0, *)
    private static func answer(for text: String) async -> [String]? {
        // A new session for every request: the model keeps no memory of the document.
        let session = LanguageModelSession(
            model: .default,
            instructions: "You find the names of people in documents such as bills, payslips and letters. Copy each name exactly as it is written in the document.")
        let prompt = "List the names of all private persons in these lines of a document. Companies and shops are not persons.\n\n" + text
        let options = GenerationOptions(sampling: .greedy, maximumResponseTokens: maximumResponseTokens)
        return try? await session.respond(to: prompt, generating: PersonNames.self, options: options).content.names
    }
    #endif

    /// The text cut at line ends into pieces the model can read in one go.
    static func parts(of text: String) -> [String] {
        var parts: [String] = []
        var current = ""
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if !current.isEmpty, current.count + line.count > charactersPerRequest {
                parts.append(current)
                current = ""
            }
            current += line + "\n"
        }
        if !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { parts.append(current) }
        return parts
    }

    /// The lines of a text as two texts of about the same length.
    static func halves(of text: String) -> [String] {
        let lines = text.split(separator: "\n")
        guard lines.count > 1 else { return [] }
        let middle = lines.count / 2
        return [lines[..<middle].joined(separator: "\n"), lines[middle...].joined(separator: "\n")]
    }

    /// The result of `work`, or nil when it is not there in time. The caller is not kept waiting even
    /// if `work` ignores cancellation.
    private static func firstResult<Value: Sendable>(within seconds: Double, of work: @escaping @Sendable () async -> Value?) async -> Value? {
        let answer = SingleAnswer<Value>()
        return await withCheckedContinuation { continuation in
            answer.deliver(to: continuation)
            let task = Task { answer.give(await work()) }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                task.cancel()
                answer.give(nil)
            }
        }
    }
}

/// Hands the first value it is given to a waiting continuation and ignores every later one.
private final class SingleAnswer<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value?, Never>?

    func deliver(to continuation: CheckedContinuation<Value?, Never>) {
        lock.lock(); defer { lock.unlock() }
        self.continuation = continuation
    }

    func give(_ value: Value?) {
        lock.lock()
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(returning: value)
    }
}
