import CaviardoCore
import SwiftUI

extension DetectionMethod {
    var title: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple Intelligence"
        case .trainedModel: return "\(Bundle.appName) AI"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .systemModel: return "Apple's on-device language model. More accurate, but takes a few seconds per page."
        case .trainedModel: return "Built into \(Bundle.appName). Faster, but less accurate."
        }
    }
}

/// Lets the user choose which model supports the fixed rules in finding personal data, whether text
/// stays selectable in the exported PDF and, on iOS, whether photos of a page are cropped to the page.
///
/// The choices only take effect with "Done". Until then they are a selection in this sheet, so trying
/// the options does not start a new analysis, and "Cancel" or an unchanged choice does nothing.
struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var selection: DetectionMethod
    @State private var cropsPhotos: Bool
    @State private var keepsText: Bool

    init(model: AppModel) {
        self.model = model
        _selection = State(initialValue: model.detectionMethod)
        _cropsPhotos = State(initialValue: model.cropsPhotos)
        _keepsText = State(initialValue: model.keepsText)
    }

    private let choices = DetectionMethod.allCases
    private let textNote: LocalizedStringKey = "In a PDF that has text, the text that is not redacted can still be selected, copied and searched. Scans and photos stay pictures without text."
    private let note: LocalizedStringKey = "Both run on this device only. Fixed rules always apply; the model adds what they miss. Amounts and dates always stay visible."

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
            Text("Export").font(.title3.bold()).padding(.top, 6)
            Toggle("Keep Text Selectable", isOn: $keepsText)
            Text(textNote).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
            Section {
                Toggle("Keep Text Selectable", isOn: $keepsText)
            } footer: {
                Text(textNote)
            }
            Section {
                Toggle("Crop Photos Automatically", isOn: $cropsPhotos)
            } footer: {
                Text("A photo of a page is cropped to the page and straightened, as the document camera does. Applies to photos and images you add from now on.")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The X discards the selection, the checkmark applies it.
            ToolbarItem(placement: .cancellationAction) { Button(role: .close) { cancel() } }
            ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { confirm() } }
        }
        #endif
    }

    /// Applies the selection. The model analyzes the open document again only if the choice changed.
    private func confirm() {
        model.isShowingSettings = false
        if cropsPhotos != model.cropsPhotos { model.cropsPhotos = cropsPhotos }
        if keepsText != model.keepsText { model.keepsText = keepsText }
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

    /// One choice with its explanation. The Mac marks the selected one with a radio button in front,
    /// iOS with a checkmark at the end, as each system does in its own lists.
    private func row(for choice: DetectionMethod) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            #if os(macOS)
            Image(systemName: selection == choice ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(selection == choice ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            #endif
            VStack(alignment: .leading, spacing: 3) {
                Text(choice.title)
                Text(choice.isAvailable ? choice.explanation : "Not available on this device.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            #if os(iOS)
            if selection == choice {
                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
            }
            #endif
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selection == choice ? .isSelected : [])
    }
}
