import AppKit
import XCTest
@testable import ConCopyCore
@testable import ConCopyUI

@MainActor
final class LiveTextPreviewTests: XCTestCase {
    func testImageFitsAndZoomCreatesScrollableBounds() {
        let image = NSSize(width: 1200, height: 600)
        let viewport = NSSize(width: 600, height: 400)
        XCTAssertEqual(LiveTextScrollView.imageFrame(image: image, viewport: viewport, zoom: 1), NSRect(x: 0, y: 50, width: 600, height: 300))
        XCTAssertEqual(LiveTextScrollView.imageFrame(image: image, viewport: viewport, zoom: 0.5), NSRect(x: 150, y: 125, width: 300, height: 150))
        XCTAssertEqual(LiveTextScrollView.imageFrame(image: image, viewport: viewport, zoom: 3), NSRect(x: 0, y: 0, width: 1800, height: 900))
        XCTAssertEqual(LiveTextScrollView.imageFrame(image: NSSize(width: 300, height: 600), viewport: viewport, zoom: 1), NSRect(x: 200, y: 0, width: 200, height: 400))
        XCTAssertEqual(LiveTextScrollView.imageFrame(image: .zero, viewport: viewport, zoom: 1), .zero)
    }

    func testSelectionAndModifiersPreserveNativeKeyboardHandling() throws {
        func event(_ key: UInt16, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: key))
        }
        for key: UInt16 in [124, 125, 126] {
            XCTAssertEqual(PreviewInteraction.navigationKey(try event(key, [.function, .numericPad]), selecting: false), key)
            XCTAssertNil(PreviewInteraction.navigationKey(try event(key), selecting: true))
            for modifier: NSEvent.ModifierFlags in [.shift, .option, .command, .control] {
                XCTAssertNil(PreviewInteraction.navigationKey(try event(key, modifier), selecting: false))
            }
        }
        XCTAssertEqual(PreviewInteraction.navigationKey(try event(53), selecting: true), 53)
        for key: UInt16 in [49, 123, 8, 46] {
            XCTAssertNil(PreviewInteraction.navigationKey(try event(key), selecting: false))
        }
    }

    func testPartialTextCopyUsesInternalMarkerAndMissingSelectionPreservesClipboard() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        PreviewInteraction.copy("solo una parte\nè selezionata", to: board)
        XCTAssertEqual(board.string(forType: .string), "solo una parte\nè selezionata")
        XCTAssertEqual(board.string(forType: PasteInjector.internalPasteMarker), "1")
        let count = board.changeCount
        XCTAssertFalse(PreviewInteraction().copySelection(to: board))
        XCTAssertEqual(board.changeCount, count)
    }

    func testLiveTextCopyRemovesOldFormatsAndCannotLoopBackIntoHistory() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let monitor = ClipboardMonitor(pasteboard: board)
        board.setString("file:///private/previous-document", forType: .fileURL)
        board.setData(Data("previous rich text".utf8), forType: .rtf)

        let selection = "Selezione 👩🏽‍💻 e\u{301} 中文\n<script>alert('test')</script>"
        PreviewInteraction.copy(selection, to: board)

        XCTAssertEqual(board.string(forType: .string), selection)
        XCTAssertNil(board.data(forType: .rtf))
        XCTAssertNil(board.string(forType: .fileURL))
        XCTAssertNil(monitor.checkForChanges())
        XCTAssertNil(monitor.checkForChanges())
    }

    func testLargeUnicodeSelectionRoundTripsWithoutTruncationOrReingestion() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let monitor = ClipboardMonitor(pasteboard: board)
        let selection = String(repeating: "testo sintetico 👨‍👩‍👧‍👦 e\u{301} 漢字\n", count: 16_384)

        PreviewInteraction.copy(selection, to: board)

        XCTAssertEqual(board.string(forType: .string), selection)
        XCTAssertNil(monitor.checkForChanges())
    }

    func testZoomLayoutAcrossRepeatedUpdates() {
        // Benchmark our layout calculation without initializing VisionKit's native
        // interaction services in the command-line test runner. Native end-to-end
        // timings are covered by the opt-in ImagePreviewPerformanceTests.
        let image = NSSize(width: 7680, height: 4320)
        let viewport = NSSize(width: 1200, height: 800)
        var lastFrame = NSRect.zero
        for step in 0..<200 {
                lastFrame = LiveTextScrollView.imageFrame(
                    image: image, viewport: viewport,
                    zoom: 0.5 + CGFloat(step % 11) * 0.25)
        }
        XCTAssertGreaterThan(lastFrame.width, 0)
        XCTAssertGreaterThan(lastFrame.height, 0)
    }
}
