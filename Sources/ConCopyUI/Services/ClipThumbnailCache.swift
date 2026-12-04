import AppKit

/// Keeps loaded thumbnails stable while their clips remain in the current results.
@MainActor
final class ClipThumbnailCache {
    private let cache: NSCache<NSUUID, NSImage>
    private var activeIDs = Set<UUID>()
    private var retainedImages: [UUID: NSImage] = [:]

    init(cache: NSCache<NSUUID, NSImage> = NSCache()) {
        self.cache = cache
        cache.countLimit = 256
    }

    func retainImages(for ids: Set<UUID>) {
        activeIDs = ids
        retainedImages = retainedImages.filter { ids.contains($0.key) }
    }

    func image(for id: UUID) -> NSImage? {
        if let image = retainedImages[id] { return image }
        guard let image = cache.object(forKey: id as NSUUID) else { return nil }
        if activeIDs.contains(id) { retainedImages[id] = image }
        return image
    }

    func insert(_ image: NSImage, for id: UUID) {
        cache.setObject(image, forKey: id as NSUUID)
        if activeIDs.contains(id) { retainedImages[id] = image }
    }
}
