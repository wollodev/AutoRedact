import AutoRedactCore
import SwiftUI

extension DetectionMethod {
    var title: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple Intelligence"
        case .trainedModel: return "AutoRedact model"
        case .rules: return "Rules only"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple's on-device language model. Finds the most and takes a few seconds per page."
        case .trainedModel: return "AutoRedact's own small model. Fast and available on every device."
        case .rules: return "Fixed formats, labels and address blocks only. Fastest, but misses names in running text and unusual numbers."
        }
    }
}

/// Lets the user choose what supports the fixed rules in finding personal data.
struct SettingsView: View {
    @Bindable var model: AppModel

    private let choices: [DetectionMethod] = [.systemModel, .trainedModel, .rules]
    private let note: LocalizedStringKey = "All three run on this device only. The rules always apply; a model adds what they miss. Amounts and dates always stay visible."

    var body: some View {
        #if os(macOS)
        // One column, so the title, the choices and the note share the same left edge.
        VStack(alignment: .leading, spacing: 14) {
            Text("Detection").font(.title3.bold())
            Text("Find personal data with").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(choices, id: \.self) { choice in choiceButton(choice) }
            }
            Text(note).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Done") { model.isShowingSettings = false }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
        #else
        Form {
            Section {
                ForEach(choices, id: \.self) { choice in choiceButton(choice) }
            } header: {
                Text("Find personal data with")
            } footer: {
                Text(note)
            }
        }
        #endif
    }

    private func choiceButton(_ choice: DetectionMethod) -> some View {
        Button { model.detectionMethod = choice } label: { row(for: choice) }
            .buttonStyle(.plain)
            .disabled(!choice.isAvailable)
    }

    private func row(for choice: DetectionMethod) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: model.detectionMethod == choice ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(model.detectionMethod == choice ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            VStack(alignment: .leading, spacing: 3) {
                Text(choice.title)
                Text(choice.isAvailable ? choice.explanation : "Not available on this device.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(model.detectionMethod == choice ? .isSelected : [])
    }
}

/// What the analysis is doing right now, with a bar that fills up.
struct AnalysisProgressView: View {
    let progress: PipelineProgress?

    var body: some View {
        VStack(spacing: 10) {
            ProgressView(value: progress?.fraction ?? 0).frame(maxWidth: 280)
            Text(label).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var label: LocalizedStringKey {
        switch progress?.step {
        case .readingText(let page, let count): return "Reading text, page \(page) of \(count)"
        case .askingModel(let page, let count): return "Looking for personal data, page \(page) of \(count)"
        case .lookingAtImages(let page, let count): return "Looking for codes and faces, page \(page) of \(count)"
        case .loading, nil: return "Loading …"
        }
    }
}
