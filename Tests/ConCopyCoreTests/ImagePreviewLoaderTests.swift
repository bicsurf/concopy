import AppKit
import XCTest
@testable import ConCopyCore
@testable import ConCopyUI

final class ImagePreviewLoaderTests: XCTestCase {
    private func png() throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 3,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.setColor(.red, atX: 0, y: 0)
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    func testUnreadableFirstRepresentationFallsBackToNextRaster() throws {
        let data = try png()
        let first = ClipPayloadRecord(clipId: UUID(), utiType: "public.tiff", byteSize: 1)
        let second = ClipPayloadRecord(clipId: first.clipId, utiType: "public.png", byteSize: data.count)
        enum ReadError: Error { case missing }
        let result = ImagePreviewLoader.load(payloads: [first, second]) { payload in
            if payload.id == first.id { throw ReadError.missing }
            return data
        }
        XCTAssertEqual(result?.resolution, "2 × 3")
        XCTAssertEqual(result?.image.width, 2)
        XCTAssertEqual(result?.image.height, 3)
    }

    func testEmptyAndUndecodableRepresentationsDoNotHideValidImage() throws {
        let data = try png()
        let clipID = UUID()
        let payloads = [Data(), Data("invalid image".utf8), data].map {
            ClipPayloadRecord(clipId: clipID, utiType: "public.png", inlineData: $0, byteSize: $0.count)
        }
        let result = ImagePreviewLoader.load(payloads: payloads) { $0.inlineData ?? Data() }
        XCTAssertEqual(result?.resolution, "2 × 3")
    }

    func testUnavailableOnlyWhenNoRasterCanBeDecoded() {
        let payload = ClipPayloadRecord(clipId: UUID(), utiType: "public.png", byteSize: 0)
        XCTAssertNil(ImagePreviewLoader.load(payloads: [payload]) { _ in Data() })
        XCTAssertNil(ImagePreviewLoader.load(payloads: []) { _ in Data() })
    }
}
