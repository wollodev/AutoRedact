import SwiftUI
#if os(iOS)
import VisionKit
#endif

/// Shown while no document is loaded.
struct StartView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "doc.viewfinder").font(.system(size: 64)).foregroundStyle(.tint)
            Text("Redact documents automatically").font(.title2.bold()).multilineTextAlignment(.center)
            Text("Names, addresses, bank details and ID numbers are blacked out. Amounts and costs stay visible. Everything runs on this device only.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            #if os(macOS)
            Text("Drop a PDF or scan here, or choose a file.").foregroundStyle(.secondary)
            Button("Choose Files …") { model.isImporting = true }.padding(.top, 6)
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
    }
}
