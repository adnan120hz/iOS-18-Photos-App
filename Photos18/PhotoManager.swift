import Photos
import SwiftUI

/// Loads the user's real photo library (Photos framework) and groups assets by day.
/// If access is denied the grid is simply empty — the app never crashes.
final class PhotoManager: ObservableObject {
    @Published var assets: [PHAsset] = []
    @Published var albums: [PHAssetCollection] = []
    @Published var sharedAlbums: [PHAssetCollection] = []
    @Published var authorization: PHAuthorizationStatus = .notDetermined

    private let imageManager = PHCachingImageManager()

    init() {
        requestAccess()
    }

    func requestAccess() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.authorization = status
                if status == .authorized || status == .limited {
                    self.fetchAssets()
                    self.fetchAlbums()
                }
            }
        }
    }

    func fetchAssets() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: options)
        var list: [PHAsset] = []
        list.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            list.append(asset)
        }
        assets = list
    }

    func fetchAlbums() {
        let albumResult = PHAssetCollection.fetchAssetCollections(
            with: .album, subtype: .albumRegular, options: nil)
        var found: [PHAssetCollection] = []
        albumResult.enumerateObjects { collection, _, _ in
            found.append(collection)
        }
        albums = found

        let sharedResult = PHAssetCollection.fetchAssetCollections(
            with: .album, subtype: .albumCloudShared, options: nil)
        var shared: [PHAssetCollection] = []
        sharedResult.enumerateObjects { collection, _, _ in
            shared.append(collection)
        }
        sharedAlbums = shared
    }

    // MARK: - Images

    func requestThumbnail(for asset: PHAsset, targetSize: CGSize, completion: @escaping (UIImage?) -> Void) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            completion(image)
        }
    }

    func requestFullImage(for asset: PHAsset, completion: @escaping (UIImage?) -> Void) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        imageManager.requestImage(
            for: asset,
            targetSize: PHImageManagerMaximumSize,
            contentMode: .aspectFit,
            options: options
        ) { image, _ in
            completion(image)
        }
    }

    // MARK: - Grouping by day (Recent Days)

    struct DayGroup: Identifiable {
        let id: Date
        let date: Date
        let assets: [PHAsset]

        var label: String {
            let calendar = Calendar.current
            if calendar.isDateInToday(date) { return "Today" }
            if calendar.isDateInYesterday(date) { return "Yesterday" }
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d"
            return formatter.string(from: date)
        }

        // Full date for the Days sheet (ref6): "Aug 5" this year, "Aug 5, 2024" otherwise.
        var fullLabel: String {
            let calendar = Calendar.current
            let formatter = DateFormatter()
            if calendar.component(.year, from: date) == calendar.component(.year, from: Date()) {
                formatter.dateFormat = "MMM d"
            } else {
                formatter.dateFormat = "MMM d, yyyy"
            }
            return formatter.string(from: date)
        }
    }

    var days: [DayGroup] {
        let calendar = Calendar.current
        var buckets: [Date: [PHAsset]] = [:]
        for asset in assets {
            let day = calendar.startOfDay(for: asset.creationDate ?? Date())
            buckets[day, default: []].append(asset)
        }
        return buckets.keys.sorted(by: >).map { DayGroup(id: $0, date: $0, assets: buckets[$0] ?? []) }
    }

    // MARK: - Helpers

    func firstAsset(where predicate: (PHAsset) -> Bool) -> PHAsset? {
        assets.first(where: predicate)
    }

    func assetCount(in collection: PHAssetCollection) -> Int {
        PHAsset.fetchAssets(in: collection, options: nil).count
    }

    static func durationString(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let minutes = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", minutes, secs)
    }

    static func itemCountString(_ count: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        let text = formatter.string(from: NSNumber(value: count)) ?? "\(count)"
        return "\(text) Items"
    }
}
