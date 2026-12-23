import AVKit
import Photos
import SwiftUI

/// Loads a photo or video preview, from iCloud if necessary.
struct AssetImage: View {
    let asset: PHAsset
    let pointSize: CGSize
    let contentMode: ContentMode

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var request: PHImageRequestID?
    @State private var failed = false

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(systemName: "icloud.slash")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Vorschau nicht verfügbar")
            } else {
                ProgressView()
            }
        }
        .frame(width: pointSize.width, height: pointSize.height)
        .clipped()
        .onAppear(perform: load)
        .onDisappear(perform: cancel)
    }

    private func load() {
        guard request == nil else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        request = PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(
                width: pointSize.width * displayScale,
                height: pointSize.height * displayScale
            ),
            contentMode: contentMode == .fill ? .aspectFill : .aspectFit,
            options: options
        ) { result, info in
            if let result {
                image = result
            } else if info?[PHImageErrorKey] != nil {
                failed = true
            }
        }
    }

    private func cancel() {
        if let request {
            PHImageManager.default().cancelImageRequest(request)
        }
        request = nil
    }
}

/// Plays a video in full screen.
struct VideoPlayerView: View {
    let asset: PHAsset

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let player {
                    VideoPlayer(player: player)
                } else if failed {
                    Text("Das Video konnte nicht geladen werden.").foregroundStyle(.white)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .onAppear(perform: load)
        .onDisappear { player?.pause() }
    }

    private func load() {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .automatic
        PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, _ in
            DispatchQueue.main.async {
                guard let item else {
                    failed = true
                    return
                }
                let player = AVPlayer(playerItem: item)
                self.player = player
                player.play()
            }
        }
    }
}
