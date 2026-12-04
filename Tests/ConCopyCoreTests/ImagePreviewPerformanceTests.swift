import AppKit
import CryptoKit
import VisionKit
import XCTest
@testable import ConCopyCore
@testable import ConCopyUI

/// Opt-in because Vision/Live Text timings depend on the machine and OS models.
@MainActor
final class ImagePreviewPerformanceTests: XCTestCase {
    func testOverlayTracksImageAtEveryZoom() throws {
        guard ProcessInfo.processInfo.environment["CONCOPY_IMAGE_PERFORMANCE_OUTPUT"] != nil else {
            throw XCTSkip("Run scripts/image-performance.py to exercise the native VisionKit overlay")
        }
        let view = LiveTextScrollView(image: NSImage(size: NSSize(width: 1200, height: 600)), analyze: false)
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        for zoom: CGFloat in [0.5, 1, 3] {
            view.zoom = zoom
            view.layout()
            XCTAssertEqual(view.overlay.frame, view.imageView.bounds)
            XCTAssertGreaterThanOrEqual(view.documentView?.frame.width ?? 0, view.imageView.frame.maxX)
            XCTAssertGreaterThanOrEqual(view.documentView?.frame.height ?? 0, view.imageView.frame.maxY)
        }
        XCTAssertTrue(view.overlay.trackingImageView === view.imageView)
        XCTAssertEqual(view.overlay.preferredInteractionTypes, .textSelection)
    }

    func testRealRasterPipeline() async throws {
        guard let output = ProcessInfo.processInfo.environment["CONCOPY_IMAGE_PERFORMANCE_OUTPUT"] else {
            throw XCTSkip("Run scripts/image-performance.py to measure the raster pipeline")
        }
        guard ImageAnalyzer.isSupported else {
            XCTFail("Live Text unavailable: cannot establish or compare a complete baseline")
            return
        }
        var measurements: [String: [Double]] = [:]
        var hashes: [String: String] = [:]
        for name in ["document", "screenshot", "real-screenshot"] {
            let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "ImagePerformance"))
            let bytes = try Data(contentsOf: url)
            hashes[name] = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            let expectedText = name == "real-screenshot" ? "Text" : "Atlas"
            // First invocation warms framework/model caches; retained separately from steady state.
            for iteration in 0..<6 {
                var start = ProcessInfo.processInfo.systemUptime
                let loaded = try await Task.detached {
                    try autoreleasepool { () -> Data in
                        let data = try Data(contentsOf: url)
                        guard let bitmap = NSBitmapImageRep(data: data), bitmap.bitmapData != nil,
                              bitmap.pixelsWide >= 600 else {
                            throw NSError(domain: "ImagePerformance.Decode", code: 1)
                        }
                        return data
                    }
                }.value
                record(name, "load", iteration, start, into: &measurements)
                start = ProcessInfo.processInfo.systemUptime
                let text = await Task.detached {
                    autoreleasepool { ImageTextRecognizer.recognizeText(from: loaded) }
                }.value
                XCTAssertTrue(text?.localizedCaseInsensitiveContains(expectedText) == true, "OCR must recognize fixture text")
                record(name, "ocr", iteration, start, into: &measurements)
                let image = try XCTUnwrap(NSImage(data: loaded))
                start = ProcessInfo.processInfo.systemUptime
                let view = LiveTextScrollView(image: image)
                view.frame = NSRect(x: 0, y: 0, width: 900, height: 700)
                view.layoutSubtreeIfNeeded()
                await view.analysisTask?.value
                let analysis = try XCTUnwrap(view.overlay.analysis, "Live Text must finish successfully")
                XCTAssertTrue(analysis.transcript.localizedCaseInsensitiveContains(expectedText))
                record(name, "liveText", iteration, start, into: &measurements)
                for zoom: CGFloat in [0.5, 1, 2, 4] {
                    view.zoom = zoom
                    view.needsLayout = true
                    view.layoutSubtreeIfNeeded()
                    XCTAssertEqual(view.overlay.frame, view.imageView.bounds)
                }
                view.overlay.analysis = nil
            }
        }
        let report: [String: Any] = [
            "schema": 1,
            "environment": "\(ProcessInfo.processInfo.operatingSystemVersionString)|\(ProcessInfo.processInfo.processorCount) CPUs",
            "fixtures": hashes,
            "samplesMilliseconds": measurements
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: output), options: .atomic)
    }

    private func record(_ image: String, _ stage: String, _ iteration: Int, _ start: Double,
                        into measurements: inout [String: [Double]]) {
        let key = "\(image).\(stage)" + (iteration == 0 ? ".first" : "")
        measurements[key, default: []].append((ProcessInfo.processInfo.systemUptime - start) * 1000)
    }
}
