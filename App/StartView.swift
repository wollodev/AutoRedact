import AutoRedactCore
import SwiftUI
#if os(iOS)
import VisionKit
#endif

/// Shown while no document is loaded. The first time, a dialog asks which model to use.
struct StartView: View {
    @Bindable var model: AppModel
    @State private var isAskingForModel = false

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "doc.viewfinder").font(.system(size: 64)).foregroundStyle(.tint)
            Text("Redact documents automatically").font(.title2.bold()).multilineTextAlignment(.center)
            Text("Names, addresses, bank details and ID numbers are blacked out. Amounts and costs stay visible. Everything runs on this device only.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            #if os(macOS)
            Text("Drop a PDF or scan here, or choose a file.").foregroundStyle(.secondary)
            Button("Choose Files…") { model.isImporting = true }.padding(.top, 6)
            Spacer()
            #else
            Spacer()
            if VNDocumentCameraViewController.isSupported {
                Button { model.isScanning = true } label: {
                    Label("Scan Document", systemImage: "camera").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            Button { model.isPickingPhotos = true } label: {
                Label("Choose Photos", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button { model.isImporting = true } label: {
                Label("Choose Files", systemImage: "folder").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            #endif
        }
        .controlSize(.large)
        .padding(24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(macOS)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [8]))
                .padding(24)
        }
        #endif
        .onAppear { isAskingForModel = model.shouldAskForDetectionMethod }
        .sheet(isPresented: $isAskingForModel) {
            DetectionMethodQuestion(model: model).interactiveDismissDisabled()
        }
    }
}

/// The dialog that asks, once, which model should find the personal data. It comes up the first time
/// the app is opened. Afterwards the choice can be changed in the settings.
struct DetectionMethodQuestion: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    /// The more thorough model is the one suggested.
    @State private var selection = DetectionMethod.systemModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Which model should find the personal data?").font(.title3.bold())
                .fixedSize(horizontal: false, vertical: true)
            DetectionMethodPicker(selection: $selection)
            Text("You can change this at any time with the gear button.")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            #if os(macOS)
            HStack {
                Spacer()
                Button("Continue") { confirm() }.keyboardShortcut(.defaultAction)
            }
            #else
            Spacer(minLength: 0)
            Button { confirm() } label: { Text("Continue").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
            #endif
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 440)
        #else
        .padding(.top, 12)
        .presentationDetents([.medium])
        #endif
    }

    private func confirm() {
        model.detectionMethod = selection
        model.hasChosenDetectionMethod = true
        dismiss()
    }
}

/// The two models to choose from, the more thorough one first.
struct DetectionMethodPicker: View {
    @Binding var selection: DetectionMethod

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(DetectionMethod.allCases, id: \.self) { method in
                Button { selection = method } label: { row(for: method) }
                    .buttonStyle(.plain)
                    .disabled(!method.isAvailable)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(for method: DetectionMethod) -> some View {
        let isSelected = selection == method
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            VStack(alignment: .leading, spacing: 3) {
                Text(method.title).fontWeight(.medium)
                Text(method.isAvailable ? method.explanation : "Not available on this device.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(isSelected ? AnyShapeStyle(.tint.opacity(0.1)) : AnyShapeStyle(Color.primary.opacity(0.05)), in: shape)
        .overlay { shape.strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.08)), lineWidth: isSelected ? 1.5 : 1) }
        .contentShape(shape)
        .opacity(method.isAvailable ? 1 : 0.55)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
