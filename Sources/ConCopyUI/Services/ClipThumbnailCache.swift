import AppKit

/// Keeps recent thumbnails stable, with a shared budget for active and cached images.
@MainActor
final class ClipThumbnailCache {
    private struct Entry {
        let cost: Int
        var lastAccess: UInt64
    }

    private let cache: NSCache<NSUUID, NSImage>
    private let byteLimit: Int
    private let countLimit: Int
    private var activeIDs = Set<UUID>()
    private var retainedImages: [UUID: NSImage] = [:]
    private var entries: [UUID: Entry] = [:]
    private var totalCost = 0
    private var accessCounter: UInt64 = 0

    init(
        cache: NSCache<NSUUID, NSImage> = NSCache(),
        byteLimit: Int = 64 * 1024 * 1024,
        countLimit: Int = 256
    ) {
        self.cache = cache
        self.byteLimit = max(0, byteLimit)
        self.countLimit = max(0, countLimit)
        cache.totalCostLimit = self.byteLimit
        cache.countLimit = self.countLimit
    }

    func retainImages(for ids: Set<UUID>) {
        activeIDs = ids
        retainedImages = retainedImages.filter { ids.contains($0.key) }
    }

    func image(for id: UUID) -> NSImage? {
        guard let image = retainedImages[id] ?? cache.object(forKey: id as NSUUID) else {
            remove(id)
            return nil
        }
        accessCounter &+= 1
        entries[id]?.lastAccess = accessCounter
        if activeIDs.contains(id) { retainedImages[id] = image }
        return image
    }

    func insert(_ image: NSImage, for id: UUID) {
        remove(id)
        // Account for decoded pixels, rather than the much smaller compressed PNG size.
        let representationCost = image.representations.reduce(0) { total, rep in
            let pixelCost = max(1, rep.pixelsWide) * max(1, rep.pixelsHigh) * 4
            let bitmapCost = (rep as? NSBitmapImageRep).map { $0.bytesPerRow * $0.pixelsHigh } ?? 0
            return total + max(pixelCost, bitmapCost)
        }
        let cost = max(representationCost, max(1, Int(image.size.width)) * max(1, Int(image.size.height)) * 4)
        guard countLimit > 0, cost > 0, cost <= byteLimit else { return }
        while entries.count >= countLimit || totalCost > byteLimit - cost {
            guard let oldest = entries.min(by: { $0.value.lastAccess < $1.value.lastAccess })?.key else {
                break
            }
            remove(oldest)
        }
        accessCounter &+= 1
        entries[id] = Entry(cost: cost, lastAccess: accessCounter)
        totalCost += cost
        cache.setObject(image, forKey: id as NSUUID, cost: cost)
        if activeIDs.contains(id) { retainedImages[id] = image }
    }

    private func remove(_ id: UUID) {
        if let entry = entries.removeValue(forKey: id) { totalCost -= entry.cost }
        retainedImages.removeValue(forKey: id)
        cache.removeObject(forKey: id as NSUUID)
    }
}
