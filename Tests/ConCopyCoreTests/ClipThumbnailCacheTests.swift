import AppKit
import Testing

@testable import ConCopyUI

@MainActor
struct ClipThumbnailCacheTests {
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
