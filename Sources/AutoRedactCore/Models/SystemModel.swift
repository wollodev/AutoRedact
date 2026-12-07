import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Asks the language model built into the system (Apple Intelligence) for the personal information in a text.
///
/// Only the model that runs on this device is used, never one of Apple's cloud models. Where it is
/// missing, switched off or still downloading, detection works without it.
public enum SystemModel {
    /// Whether the model can be used on this device right now.
    public static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    /// Asks the system to load the model, so the first question does not have to wait for that.
    public static func prepare() {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *), SystemLanguageModel.default.isAvailable { session().prewarm() }
        #endif
    }

    /// The full names of people in the text, as the model wrote them down. Nil when the model is not
    /// available, fails or takes too long.
    public static func names(in text: String) async -> [Suggestion]? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            return await firstResult(within: secondsPerQuestion) {
                await ask(about: text) { part in
                    let prompt = "List the names of all private persons in these lines of a document. Companies and shops are not persons.\n\n" + part
                    return try? await session().respond(to: prompt, generating: PersonNames.self, options: options).content.names.map { Suggestion($0, .name) }
                }
            }
        }
        #endif
        return nil
    }

    /// Addresses, bank details, contact details and identifying numbers in the text. Nil when the
    /// model is not available, fails or takes too long.
    public static func details(in text: String) async -> [Suggestion]? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            return await firstResult(within: secondsPerQuestion) {
                await ask(about: text) { part in
                    let prompt = "List the addresses, bank details, contact details and identifying numbers in these lines of a document.\n\n" + part
                    guard let found = try? await session().respond(to: prompt, generating: PersonalDetails.self, options: options).content else { return nil }
                    return found.addresses.map { Suggestion($0, .address) } + found.bankDetails.map { Suggestion($0, .bank) }
                        + found.contactDetails.map { Suggestion($0, .contact) } + found.identifyingNumbers.map { Suggestion($0, .id) }
                }
            }
        }
        #endif
        return nil
    }

    /// A question about a page takes a second or two. Much longer means the model is stuck or still loading.
    private static let secondsPerQuestion = 15.0
    /// Enough for a page full of findings. Without a limit the model sometimes repeats itself endlessly.
    private static let maximumResponseTokens = 500
    /// The model reads about 4,000 tokens at once, including its answer. Longer texts are asked in parts.
    private static let charactersPerRequest = 3000

    #if canImport(FoundationModels)
    @available(macOS 26.0, iOS 26.0, *)
    @Generable
    struct PersonNames {
        @Guide(description: "The full names of private persons, copied exactly as written. Leave out companies, shops and organisations, even when they are named after a person, and towns, streets, products and job titles.")
        var names: [String]
    }

    @available(macOS 26.0, iOS 26.0, *)
    @Generable
    struct PersonalDetails {
        @Guide(description: "Postal addresses: each street with its house number, and each postcode with its town, as separate entries.")
        var addresses: [String]
        @Guide(description: "Bank details: IBANs, BICs, account numbers, sort codes and card numbers. Only the value, without the word in front of it.")
        var bankDetails: [String]
        @Guide(description: "Phone numbers and e-mail addresses. Only the value.")
        var contactDetails: [String]
        @Guide(description: "Numbers that identify a person or a contract: customer, contract, policy, insurance, claim, tax, social security, employee, meter and ID card numbers. Only the value, without the word in front of it. Never amounts of money, dates, quantities, percentages, invoice or page numbers.")
        var identifyingNumbers: [String]
    }

    /// A new session for every request: the model keeps no memory of the document.
    @available(macOS 26.0, iOS 26.0, *)
    private static func session() -> LanguageModelSession {
        LanguageModelSession(
            model: .default,
            instructions: "You find personal information in documents such as bills, payslips, statements and letters, so that it can be blacked out. Copy every piece exactly as it is written in the document.")
    }

    @available(macOS 26.0, iOS 26.0, *)
    private static var options: GenerationOptions {
        GenerationOptions(sampling: .greedy, maximumResponseTokens: maximumResponseTokens)
    }
    #endif

    /// Asks about a text part by part and collects the answers. Nil when no part was answered.
    private static func ask(about text: String, answer: (String) async -> [Suggestion]?) async -> [Suggestion]? {
        var suggestions: [Suggestion] = []
        var hasAnswer = false
        for part in parts(of: text) {
            var answers = [await answer(part)]
            // The model's safety filter sometimes rejects harmless text. Half of it usually passes.
            if answers[0] == nil {
                answers = []
                for half in halves(of: part) { answers.append(await answer(half)) }
            }
            for answer in answers.compactMap({ $0 }) {
                suggestions += answer
                hasAnswer = true
            }
        }
        return hasAnswer ? suggestions : nil
    }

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
