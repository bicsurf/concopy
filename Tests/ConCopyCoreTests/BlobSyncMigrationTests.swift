import Foundation
import CoreGraphics
import ImageIO
import GRDB
import Testing
@testable import ConCopyCore

struct BlobSyncMigrationTests {
    private func database(_ root: URL, _ name: String) throws -> DatabaseManager {
        try DatabaseManager(diskDatabaseURL: root.appendingPathComponent(name + ".sqlite"),
            blobDirectoryURL: root.appendingPathComponent(name + "-blobs"))
    }

    private func decode(_ url: URL) throws -> CloudSyncState {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CloudSyncState.self, from: Data(contentsOf: url))
    }

    @Test func isolatedDevicesExchangeTextAndPNGInBothDirectionsAfterRestart() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cloud = root.appendingPathComponent("cloud")
        let a = try database(root, "device-a")
        let b = try database(root, "device-b")
        for (source, destination, sourceID, destinationID) in [(a, b, "a", "b"), (b, a, "b", "a")] {
            let context = try #require(CGContext(data: nil, width: 2, height: 2,
                bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(sourceID == "a" ? CGColor(red: 1, green: 0, blue: 0, alpha: 1)
                : CGColor(red: 0, green: 0, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            let pixels = try #require(context.makeImage())
            let encoded = NSMutableData()
            let encoder = try #require(CGImageDestinationCreateWithData(encoded, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(encoder, pixels, nil)
            #expect(CGImageDestinationFinalize(encoder))
            let png = encoded as Data
            let text = "ConCopy isolated sync " + sourceID
            let textClip = try source.ingestCapturedClip(CapturedClip(plainText: text, primaryType: .text))
            // Include OCR text alongside the image to ensure the binary representation survives.
            let image = try source.ingestCapturedClip(CapturedClip(plainText: "OCR " + sourceID,
                primaryType: .image, representations: ["public.png": png]))
            let sender = CloudDriveSyncWorker(databaseManager: source, customSyncDirectoryURL: cloud, deviceId: sourceID)
            #expect(await sender.performSync().status == .idle)
            let manifest = try decode(cloud.appendingPathComponent("devices-v3/" + sourceID + ".json"))
            #expect(manifest.version == 3)
            #expect(manifest.payloads.values.flatMap { $0 }.allSatisfy { $0.base64Data.isEmpty && $0.blobFilename != nil })
            let receiver = CloudDriveSyncWorker(databaseManager: destination, customSyncDirectoryURL: cloud, deviceId: destinationID)
            #expect(await receiver.performSync().status == .idle)
            #expect(try destination.fetchClip(id: textClip.id)?.plainText == text)
            #expect(try destination.fetchClip(id: image.id)?.primaryType == .image)
            let backup = try destination.makeArchive()
            let received = try #require(backup.clips.first { $0.id == image.id })
            let payload = try #require(received.payloads.first { $0.utiType == "public.png" })
            #expect(Data(base64Encoded: payload.base64Data) == png)
            let reopened = try database(root, "device-" + destinationID)
            let restarted = CloudDriveSyncWorker(databaseManager: reopened, customSyncDirectoryURL: cloud, deviceId: destinationID)
            #expect(await restarted.performSync().status == .idle)
            let restored = try reopened.makeArchive()
            #expect(restored.clips.count == backup.clips.count)
            let restoredImage = try #require(restored.clips.first { $0.id == image.id })
            let restoredPayload = try #require(restoredImage.payloads.first { $0.utiType == "public.png" })
            #expect(Data(base64Encoded: restoredPayload.base64Data) == png)
        }
    }

    @Test func legacyArchivesRemainIntactAndRecoverMissingOrCorruptMigratedBytes() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cloud = root.appendingPathComponent("cloud")
        try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
        let bytes = Data(repeating: 171, count: 1024 * 1024)
        let clip = ClipRecord(contentHash: CapturedClip.hash(bytes), primaryType: .image)
        let payload = BackupPayloadItem(utiType: "public.png", base64Data: bytes.base64EncodedString(),
            byteSize: bytes.count, sha256: CapturedClip.hash(bytes))
        let legacy = CloudSyncState(clips: [clip], payloads: [CloudSyncState.id(clip.id): [payload]])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let original = try encoder.encode(legacy)
        let legacyURL = cloud.appendingPathComponent("sync-state-v2.json")
        try original.write(to: legacyURL)
        let db = try database(root, "local")
        let worker = CloudDriveSyncWorker(databaseManager: db, customSyncDirectoryURL: cloud, deviceId: "local")
        #expect(await worker.performSync().status == .idle)
        #expect(try Data(contentsOf: legacyURL) == original)
        let publishedURL = cloud.appendingPathComponent("devices-v3/local.json")
        let published = try decode(publishedURL)
        #expect(published.version == 3)
        let reference = try #require(published.payloads[CloudSyncState.id(clip.id)]?.first)
        #expect(reference.base64Data.isEmpty)
        #expect(reference.blobFilename == CapturedClip.hash(bytes) + ".blob")
        #expect(try Data(contentsOf: publishedURL).count < 20_000)
        let blob = cloud.appendingPathComponent("blobs-v3").appendingPathComponent(try #require(reference.blobFilename))
        #expect(try Data(contentsOf: blob) == bytes)
        for corruption in [false, true] {
            if corruption { try Data("corrupted".utf8).write(to: blob) }
            else { try FileManager.default.removeItem(at: blob) }
            let restarted = CloudDriveSyncWorker(databaseManager: db, customSyncDirectoryURL: cloud, deviceId: "local")
            #expect(await restarted.performSync().status == .idle)
            #expect(try Data(contentsOf: blob) == bytes)
            #expect(try Data(contentsOf: legacyURL) == original)
        }
        let peer = try database(root, "peer")
        let peerWorker = CloudDriveSyncWorker(databaseManager: peer, customSyncDirectoryURL: cloud, deviceId: "peer")
        #expect(await peerWorker.performSync().status == .idle)
        #expect(try peer.fetchClip(id: clip.id) != nil)
        // Normal backups remain self-contained and use inline data.
        let backup = try peer.makeArchive()
        let backedUp = try #require(backup.clips.first?.payloads.first)
        #expect(backedUp.blobFilename == nil)
        #expect(Data(base64Encoded: backedUp.base64Data) == bytes)
    }

    @Test func modernManifestWaitsForBytesAndRejectsTamperingWithoutImporting() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cloud = root.appendingPathComponent("cloud")
        let devices = cloud.appendingPathComponent("devices-v3")
        try FileManager.default.createDirectory(at: devices, withIntermediateDirectories: true)
        let bytes = Data("image bytes".utf8)
        let hash = CapturedClip.hash(bytes)
        let clip = ClipRecord(contentHash: hash, primaryType: .image)
        let payload = BackupPayloadItem(utiType: "public.png", base64Data: "", byteSize: bytes.count,
            sha256: hash, blobFilename: hash + ".blob")
        let state = CloudSyncState(version: 3, clips: [clip], payloads: [CloudSyncState.id(clip.id): [payload]])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(state).write(to: devices.appendingPathComponent("peer.json"))
        let db = try database(root, "local")
        let worker = CloudDriveSyncWorker(databaseManager: db, customSyncDirectoryURL: cloud, deviceId: "local")
        #expect(await worker.performSync().status == .syncing)
        #expect(try db.fetchClip(id: clip.id) == nil)
        let blobs = cloud.appendingPathComponent("blobs-v3")
        try FileManager.default.createDirectory(at: blobs, withIntermediateDirectories: true)
        let blob = blobs.appendingPathComponent(hash + ".blob")
        try Data("tampered".utf8).write(to: blob)
        #expect(await worker.performSync().status == .error)
        #expect(try db.fetchClip(id: clip.id) == nil)
        try bytes.write(to: blob)
        #expect(await worker.performSync().status == .idle)
        #expect(try db.fetchClip(id: clip.id) != nil)
    }
}
