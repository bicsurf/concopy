import AppKit
import ConCopyCore

/// Tries every stored raster representation before declaring a preview unavailable.
/// Call on a background task: reading and decoding can involve large blobs.
enum ImagePreviewLoader {
    struct Result: Sendable {
        let image: CGImage
        let size: CGSize
        let formattedSize: String
        let resolution: String
    }

    static func load(
        payloads: [ClipPayloadRecord],
        read: (ClipPayloadRecord) throws -> Data
    ) -> Result? {
        for payload in payloads where payload.utiType == "public.png" || payload.utiType == "public.tiff" {
            let result: Result? = autoreleasepool {
                guard let data = try? read(payload), !data.isEmpty,
                      let bitmap = NSBitmapImageRep(data: data),
                      bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0,
                      let image = bitmap.cgImage else { return nil }
                // Transfer the immutable raster across actors; construct the
                // AppKit image on the main actor when the preview is updated.
                return Result(
                    image: image,
                    size: bitmap.size,
                    formattedSize: String(format: "%.1f KB", Double(data.count) / 1024),
                    resolution: "\(bitmap.pixelsWide) × \(bitmap.pixelsHigh)"
                )
            }
            if let result { return result }
        }
        return nil
    }
}
