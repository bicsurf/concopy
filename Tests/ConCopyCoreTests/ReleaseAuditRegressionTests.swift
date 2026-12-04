import AppKit
import GRDB
import XCTest
@testable import ConCopyCore
@testable import ConCopyUI

private final class AuditFailPoster: CGEventPosting, @unchecked Sendable {
    func isProcessTrusted() -> Bool { true }
    func postCommandV() -> Bool { false }
    func postTab() -> Bool { false }
}

@MainActor
final class ReleaseAuditRegressionTests: XCTestCase {
    func testNonFiniteColorsAreRejectedAndPublicInitializerIsSafe() {
        for value in ["nan", "inf", "-inf", "1e999"] {
            for input in ["rgb(\(value),0,0)", "rgb(0,\(value)%,0)", "rgba(0,0,0,\(value))", "hsl(\(value),0%,0%)", "hsl(0,\(value)%,0%)", "hsla(0,0%,0%,\(value))"] {
                XCTAssertNil(ColorParser.parse(input), input)
            }
        }
        let color = RGBAColor(red: .nan, green: .infinity, blue: -.infinity, alpha: .nan)
        XCTAssertEqual(color.hexString, "#000000")
        XCTAssertEqual(color.rgbString, "rgb(0, 0, 0)")
        XCTAssertEqual(color.hslString, "hsl(0, 0%, 0%)")
        XCTAssertEqual(RGBAColor(red: 2, green: -1, blue: 0.5).hexString, "#FF0080")
    }

    func testSnippetRespectsCopyOnlySetting() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DeepAudit-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try DatabaseManager(inMemoryWithBlobDirectoryURL: directory)
        let suite = "ReleaseAudit-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettingsManager(userDefaults: defaults)
        settings.isDirectPasteEnabled = false
        let poster = MockCGEventPoster()
        let injector = PasteInjector(eventPoster: poster, frontmostProcessIdentifier: { 4242 })
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = ClipboardViewModel(databaseManager: database, pasteInjector: injector, appSettings: settings, pasteboard: board)
        model.pasteTargetProcessIdentifier = { 4242 }
        model.pasteSnippet(SnippetRecord(shortcut: "audit", content: "audit text"))
        await model.waitForPendingLoads()
        XCTAssertEqual(board.string(forType: .string), "audit text")
        XCTAssertEqual(poster.postCommandVCalledCount, 0)
    }

    func testFailedPastePreservesQueueItem() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DeepAudit-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try DatabaseManager(inMemoryWithBlobDirectoryURL: directory)
        let suite = "ReleaseAudit-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettingsManager(userDefaults: defaults)
        settings.isDirectPasteEnabled = true
        let injector = PasteInjector(eventPoster: AuditFailPoster(), frontmostProcessIdentifier: { 4242 })
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = ClipboardViewModel(databaseManager: database, pasteInjector: injector, appSettings: settings, pasteboard: board)
        model.pasteTargetProcessIdentifier = { 4242 }
        let clip = try database.ingestCapturedClip(CapturedClip(plainText: "audit queue", primaryType: .text))
        model.queueManager.enqueue(clip)
        model.pasteNextFromQueue()
        await model.waitForPendingLoads()
        XCTAssertEqual(model.queueManager.next?.id, clip.id)
        XCTAssertTrue(model.queueManager.isPasteQueueActive)
    }
    func testQueueConsumesOnlyOneItemAfterSuccessfulCopyOrPaste() async throws {
        for directPaste in [false, true] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("QueueRegression-\(UUID())")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let database = try DatabaseManager(inMemoryWithBlobDirectoryURL: directory)
            let suite = "QueueRegression-\(UUID())"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let settings = AppSettingsManager(userDefaults: defaults)
            settings.isDirectPasteEnabled = directPaste
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            let poster = MockCGEventPoster()
            let model = ClipboardViewModel(databaseManager: database, pasteInjector: PasteInjector(eventPoster: poster, frontmostProcessIdentifier: { 4242 }), appSettings: settings, pasteboard: board)
            model.pasteTargetProcessIdentifier = { 4242 }
            let first = try database.ingestCapturedClip(CapturedClip(plainText: "first", primaryType: .text))
            let second = try database.ingestCapturedClip(CapturedClip(plainText: "second", primaryType: .text))
            model.queueManager.enqueue(contentsOf: [first, second])
            model.queueManager.pasteQueueOrder = .lifo
            model.pasteNextFromQueue()
            model.pasteNextFromQueue()
            await model.waitForPendingLoads()
            XCTAssertEqual(model.queueManager.pasteQueue.map(\.id), [first.id])
            XCTAssertEqual(board.string(forType: .string), "second")
            XCTAssertEqual(poster.postCommandVCalledCount, directPaste ? 1 : 0)
        }
    }

    func testSnippetVariablesRespectCopyOnlyAndTrustedPasteStillWorks() async throws {
        for directPaste in [false, true] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SnippetRegression-\(UUID())")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let database = try DatabaseManager(inMemoryWithBlobDirectoryURL: directory)
            let suite = "SnippetRegression-\(UUID())"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let settings = AppSettingsManager(userDefaults: defaults)
            settings.isDirectPasteEnabled = directPaste
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            let poster = MockCGEventPoster()
            let model = ClipboardViewModel(databaseManager: database, pasteInjector: PasteInjector(eventPoster: poster, frontmostProcessIdentifier: { 4242 }), appSettings: settings, pasteboard: board)
            model.pasteTargetProcessIdentifier = { 4242 }
            model.pasteSnippetWithVariables(SnippetRecord(shortcut: "audit", content: "Hello {name}"), values: ["name": "World"])
            await model.waitForPendingLoads()
            XCTAssertEqual(board.string(forType: .string), "Hello World")
            XCTAssertEqual(board.string(forType: NSPasteboard.PasteboardType("com.local.ConCopy.internalPaste")), "1")
            XCTAssertEqual(poster.postCommandVCalledCount, directPaste ? 1 : 0)
        }
    }

}
