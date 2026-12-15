import AppKit
import Testing

@testable import ConCopyUI

@MainActor
struct ClipThumbnailCacheTests {
    @Test func thousandsOfActiveThumbnailsStayWithinBudget() {
        let cache = ClipThumbnailCache(byteLimit: 4 * 1024)
        let ids = (0..<2000).map { _ in UUID() }
        cache.retainImages(for: Set(ids))
        weak var firstImage: NSImage?
        for (index, id) in ids.enumerated() {
            let image = NSImage(size: NSSize(width: 16, height: 16))
            if index == 0 { firstImage = image }
            cache.insert(image, for: id)
        }
        #expect(firstImage == nil)
        #expect(ids.filter { cache.image(for: $0) != nil }.count == 4)
        #expect(ids.suffix(4).allSatisfy { cache.image(for: $0) != nil })
    }

    @Test func countLimitEvictsLeastRecentlyUsedActiveImage() {
        let cache = ClipThumbnailCache(countLimit: 2)
        let ids = (0..<3).map { _ in UUID() }
        cache.retainImages(for: Set(ids))
        cache.insert(NSImage(size: NSSize(width: 16, height: 16)), for: ids[0])
        cache.insert(NSImage(size: NSSize(width: 16, height: 16)), for: ids[1])
        #expect(cache.image(for: ids[0]) != nil)
        cache.insert(NSImage(size: NSSize(width: 16, height: 16)), for: ids[2])
        #expect(cache.image(for: ids[1]) == nil)
        #expect(cache.image(for: ids[0]) != nil)
        #expect(cache.image(for: ids[2]) != nil)
    }

    @Test func oversizedImageIsNotRetained() {
        let cache = ClipThumbnailCache(byteLimit: 1024)
        let id = UUID()
        cache.retainImages(for: [id])
        cache.insert(NSImage(size: NSSize(width: 640, height: 640)), for: id)
        #expect(cache.image(for: id) == nil)
    }

    @Test func decodedBitmapSizeDeterminesBudget() throws {
        let cache = ClipThumbnailCache(byteLimit: 1024)
        let id = UUID()
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 640,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let image = NSImage(size: NSSize(width: 16, height: 16))
        image.addRepresentation(bitmap)
        cache.retainImages(for: [id])
        cache.insert(image, for: id)
        #expect(cache.image(for: id) == nil)
    }

    @Test func activeThumbnailSurvivesCacheEvictionAndReload() {
        let backing = NSCache<NSUUID, NSImage>()
        let cache = ClipThumbnailCache(cache: backing)
        let id = UUID()
        let image = NSImage(size: NSSize(width: 26, height: 26))
        cache.retainImages(for: [id])
        cache.insert(image, for: id)
        backing.removeAllObjects()
        cache.retainImages(for: [id, UUID()])
        #expect(cache.image(for: id) === image)

        cache.retainImages(for: [])
        #expect(cache.image(for: id) == nil)
    }

    @Test func cachedThumbnailIsRetainedWhenClipReturns() {
        let backing = NSCache<NSUUID, NSImage>()
        let cache = ClipThumbnailCache(cache: backing)
        let id = UUID()
        let image = NSImage(size: NSSize(width: 26, height: 26))
        cache.insert(image, for: id)
        cache.retainImages(for: [id])
        #expect(cache.image(for: id) === image)
        backing.removeAllObjects()
        #expect(cache.image(for: id) === image)
    }
}
