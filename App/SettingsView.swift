import AutoRedactCore
import SwiftUI

extension DetectionMethod {
    var title: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple Intelligence"
        case .trainedModel: return "AutoRedact AI"
        case .rules: return "Rules only"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple's on-device language model. Finds the most and takes a few seconds per page."
        case .trainedModel: return "Built into AutoRedact. Fast, and works on every device. Recommended."
        case .rules: return "Fixed formats, labels and address blocks only. Fastest, but misses names in running text and unusual numbers."
        }
    }
}

/// Lets the user choose what supports the fixed rules in finding personal data.
///
/// The choice only takes effect with "Done". Until then it is a selection in this sheet, so trying
/// the options does not start a new analysis, and "Cancel" or an unchanged choice does nothing.
struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var selection: DetectionMethod

    init(model: AppModel) {
        self.model = model
        _selection = State(initialValue: model.detectionMethod)
    }

    private let choices: [DetectionMethod] = [.trainedModel, .systemModel, .rules]
    private let note: LocalizedStringKey = "All three run on this device only. The rules always apply; a model adds what they miss. Amounts and dates always stay visible."

    var body: some View {
        #if os(macOS)
        // One column, so the title, the box with the choices and the note share the same left edge.
        VStack(alignment: .leading, spacing: 14) {
            Text("Detection").font(.title3.bold())
            Text("Find personal data with").foregroundStyle(.secondary)
            // The choices in one box with a tinted background, separated by hairlines.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(choices.enumerated()), id: \.element) { index, choice in
                    if index > 0 { Divider().padding(.leading, 38) }
                    choiceButton(choice).padding(.horizontal, 12).padding(.vertical, 10)
                }
            }
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
            Text(note).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { cancel() }.keyboardShortcut(.cancelAction)
                Button("Done") { confirm() }.keyboardShortcut(.defaultAction)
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
        .navigationTitle("Detection")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { cancel() } }
            ToolbarItem(placement: .confirmationAction) { Button("Done") { confirm() } }
        }
        #endif
    }

    /// Applies the selection. The model analyzes the open document again only if the choice changed.
    private func confirm() {
        model.isShowingSettings = false
        if selection != model.detectionMethod { model.detectionMethod = selection }
    }

    private func cancel() {
        model.isShowingSettings = false
    }

    private func choiceButton(_ choice: DetectionMethod) -> some View {
        Button { selection = choice } label: { row(for: choice) }
            .buttonStyle(.plain)
            .disabled(!choice.isAvailable)
    }

    private func row(for choice: DetectionMethod) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: selection == choice ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(selection == choice ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            VStack(alignment: .leading, spacing: 3) {
                Text(choice.title)
                Text(choice.isAvailable ? choice.explanation : "Not available on this device.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selection == choice ? .isSelected : [])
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
