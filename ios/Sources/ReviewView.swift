import Photos
import SwiftUI

/// The deletion list. Nothing is deleted before the user confirms here and in
/// the dialog that iOS shows afterwards.
struct ReviewView: View {
    @Environment(AppModel.self) private var model

    private let tile: CGFloat = 112

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: tile), spacing: 4)], spacing: 4) {
                ForEach(photos, id: \.localIdentifier) { asset in
                    Button {
                        withAnimation { model.restore(asset.localIdentifier) }
                    } label: {
                        AssetImage(
                            asset: asset,
                            pointSize: CGSize(width: tile, height: tile),
                            contentMode: .fill
                        )
                        .overlay(alignment: .bottomTrailing) {
                            if asset.mediaType == .video {
                                Text(Format.duration(asset.duration))
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                                    .shadow(radius: 2)
                                    .padding(6)
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "arrow.uturn.backward.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.6))
                                .font(.title3)
                                .padding(6)
                        }
                        .clipShape(.rect(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label(for: asset))
                    .accessibilityHint("Behält diese Aufnahme")
                }
            }
            .padding(8)
        }
        .overlay {
            if model.marked.count == 0 {
                ContentUnavailableView(
                    "Nichts zu löschen",
                    systemImage: "trash.slash",
                    description: Text("Aussortierte Fotos landen hier.")
                )
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.marked.count > 0 { footer }
        }
        .navigationTitle("Vor dem Löschen prüfen")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Reads `marked`, so the list follows every change of the deletion list.
    private var photos: [PHAsset] {
        model.marked.count == 0 ? [] : model.markedIDs().compactMap(model.asset)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                Task { await model.deleteMarked() }
            } label: {
                Text("\(Format.items(UInt64(model.marked.count))) löschen")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.red)
            .disabled(model.isDeleting)
            Text("Speicher: \(Format.size(model.marked)). Tippe auf ein Foto, um es zu behalten. Gelöschtes liegt noch etwa 30 Tage in „Zuletzt gelöscht“ und wird auch aus iCloud entfernt.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .background(.bar)
    }

    private func label(for asset: PHAsset) -> String {
        let kind = asset.mediaType == .video ? "Video" : "Foto"
        guard let date = asset.creationDate else { return kind }
        return "\(kind) vom \(date.formatted(date: .long, time: .shortened))"
    }
}
