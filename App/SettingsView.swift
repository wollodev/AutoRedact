import AutoRedactCore
import SwiftUI

extension NameDetection {
    var title: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple Intelligence"
        case .trainedModel: return "AutoRedact model"
        case .rules: return "Rules only"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple's on-device language model. Finds the most names and takes a second or two per page."
        case .trainedModel: return "AutoRedact's own small model. Fast and available on every device."
        case .rules: return "Titles, greetings, labels and address blocks. Fastest, but misses names in running text."
        }
    }
}

/// Lets the user choose what finds names of people beyond the fixed rules.
struct SettingsView: View {
    @Bindable var model: AppModel

    private let choices: [NameDetection] = [.systemModel, .trainedModel, .rules]
    private let note: LocalizedStringKey = "All three run on this device only. Addresses, bank details, contact details and numbers are always found by rules."

    var body: some View {
        #if os(macOS)
        // One column, so the title, the choices and the note share the same left edge.
        VStack(alignment: .leading, spacing: 14) {
            Text("Name Detection").font(.title3.bold())
            Text("Find names with").foregroundStyle(.secondary)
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
                Text("Find names with")
            } footer: {
                Text(note)
            }
        }
        #endif
    }

    private func choiceButton(_ choice: NameDetection) -> some View {
        Button { model.nameDetection = choice } label: { row(for: choice) }
            .buttonStyle(.plain)
            .disabled(!choice.isAvailable)
    }

    private func row(for choice: NameDetection) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: model.nameDetection == choice ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(model.nameDetection == choice ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            VStack(alignment: .leading, spacing: 3) {
                Text(choice.title)
                Text(choice.isAvailable ? choice.explanation : "Not available on this device.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(model.nameDetection == choice ? .isSelected : [])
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
        case .findingNames(let page, let count): return "Finding names, page \(page) of \(count)"
        case .lookingAtImages(let page, let count): return "Looking for codes and faces, page \(page) of \(count)"
        case .loading, nil: return "Loading …"
        }
    }
}
