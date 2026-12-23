import Photos
import UIKit

/// Thin wrapper around PhotoKit. Holds no state about decisions.
enum PhotoLibrary {
    static func loadAssets() -> [PHAsset] {
        let options = PHFetchOptions()
        // Synced and shared items cannot be deleted from here.
        options.includeAssetSourceTypes = [.typeUserLibrary]
        let result = PHAsset.fetchAssets(with: options)
        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            if asset.mediaType == .image || asset.mediaType == .video {
                assets.append(asset)
            }
        }
        return assets
    }

    static func describe(_ assets: [PHAsset], calendar: Calendar) -> [Asset] {
        assets.map { asset in
            guard let date = asset.creationDate else {
                return Asset(id: asset.localIdentifier, takenAt: 0, month: 0)
            }
            let parts = calendar.dateComponents([.year, .month], from: date)
            return Asset(
                id: asset.localIdentifier,
                takenAt: Int64(date.timeIntervalSince1970),
                month: UInt32(clamping: (parts.year ?? 0) * 100 + (parts.month ?? 0))
            )
        }
    }

    /// Size of all files that belong to the photo, such as the original, edits
    /// and the video of a Live Photo. PhotoKit offers no public property for
    /// this, so the result is nil if the system does not reveal it.
    static func fileSize(of asset: PHAsset) -> UInt64? {
        let selector = NSSelectorFromString("fileSize")
        var total: UInt64 = 0
        for resource in PHAssetResource.assetResources(for: asset) {
            guard resource.responds(to: selector),
                  let size = resource.value(forKey: "fileSize") as? NSNumber
            else { return nil }
            total += size.uint64Value
        }
        return total > 0 ? total : nil
    }

    /// Shows the system's confirmation. Returns false if the user cancels.
    static func delete(_ assets: [PHAsset]) async throws -> Bool {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }
            return true
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return false
        }
    }
}

/// Reports changes made in other apps or through iCloud.
final class PhotoLibraryObserver: NSObject, PHPhotoLibraryChangeObserver {
    private let onChange: @Sendable () -> Void

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        onChange()
    }
}
