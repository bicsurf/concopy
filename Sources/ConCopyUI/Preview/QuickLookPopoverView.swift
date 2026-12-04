import AppKit
import ConCopyCore
import SwiftUI

public struct QuickLookPopoverView: View {
    public let clip: ClipRecord
    public let databaseManager: DatabaseManager
    public var onPrevious: (() -> Void)? = nil
    public var onNext: (() -> Void)? = nil
    public let onClose: () -> Void

    @State private var fileURLs: [URL] = []
    @State private var fileExists = false
    @State private var previewImage: NSImage?
    @State private var imageLoadID = UUID()
    @State private var interaction = PreviewInteraction()
    @State private var imageResolution: String = ""
    @State private var imageSizeKB: String = ""
    @State private var zoomScale: CGFloat = 1.0
    @State private var isCopiedText = false
    @State private var imageLoadError: String? = nil
    @State private var eventMonitor: Any? = nil

    public init(
        clip: ClipRecord,
        databaseManager: DatabaseManager,
        onPrevious: (() -> Void)? = nil,
        onNext: (() -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.clip = clip
        self.databaseManager = databaseManager
        self.onPrevious = onPrevious
        self.onNext = onNext
        self.onClose = onClose
        self._previewImage = State(initialValue: nil)
        self._imageResolution = State(initialValue: "")
        self._imageSizeKB = State(initialValue: "")
        self._zoomScale = State(initialValue: 1.0)
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header bar
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .foregroundColor(.accentColor)
                Text(clip.primaryType.rawValue.capitalized)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                PanelIconButton(title: "Close preview", systemImage: "xmark", action: onClose)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(nsColor: .controlBackgroundColor))

            Divider()

            // Preview Content
            Group {
                switch clip.primaryType {
                case .image:
                    imagePreviewView
                case .url:
                    urlPreviewView
                case .file:
                    filePreviewView
                default:
                    textPreviewView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(
            minWidth: clip.primaryType == .image ? 640 : 420,
            idealWidth: clip.primaryType == .image ? 900 : 480,
            maxWidth: clip.primaryType == .image ? 1200 : 640,
            minHeight: clip.primaryType == .image ? 480 : 320,
            idealHeight: clip.primaryType == .image ? 680 : 400,
            maxHeight: clip.primaryType == .image ? 900 : 560
        )
        .background(Color(nsColor: .windowBackgroundColor))
        .background(PreviewWindowReader(interaction: interaction))
        .onAppear {
            loadImageDataIfNeeded()
            loadFileURLsIfNeeded()
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard let window = interaction.view?.window, event.window === window else { return event }
                let textSelection = (window.firstResponder as? NSText)?.selectedRange.length ?? 0 > 0
                if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
                   event.keyCode == 8, !textSelection, interaction.copySelection() {
                    return nil
                }
                switch PreviewInteraction.navigationKey(event, selecting: interaction.hasSelection || textSelection) {
                case 126: onPrevious?(); return nil
                case 125: onNext?(); return nil
                case 124, 53: onClose(); return nil
                default: break
                }
                return event
            }
        }
        .onDisappear {
            imageLoadID = UUID()
            if let monitor = eventMonitor {
                NSEvent.removeMonitor(monitor)
                eventMonitor = nil
            }
        }
        .onChange(of: clip.id) { _, _ in
            previewImage = nil
            imageLoadError = nil
            imageResolution = ""
            imageSizeKB = ""
            zoomScale = 1.0
            loadImageDataIfNeeded()
            fileURLs = []
            fileExists = false
            loadFileURLsIfNeeded()
        }
    }

    private var iconName: String {
        switch clip.primaryType {
        case .image: return "photo"
        case .url: return "link"
        case .file: return "doc"
        default: return "text.alignleft"
        }
    }

    // MARK: - Text Preview
    private var textPreviewView: some View {
        let text = clip.plainText ?? ""
        let chars = text.count
        let words = text.split(whereSeparator: \.isWhitespace).count
        let lines = text.components(separatedBy: .newlines).count

        return VStack(spacing: 0) {
            ScrollView {
                Text(text)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }

            Divider()

            HStack {
                Text("\(chars) characters  •  \(words) words  •  \(lines) lines")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("Copied: \(clip.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor))
        }
    }

    // MARK: - Image Preview
    private var imagePreviewView: some View {
        VStack(spacing: 0) {
            Group {
                if let image = previewImage {
                    LiveTextImagePreview(image: image, zoom: zoomScale, interaction: interaction)
                        .id(clip.id)
                } else if let error = imageLoadError {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView("Loading image...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            if let recognized = clip.plainText?.trimmingCharacters(in: .whitespacesAndNewlines), !recognized.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label("Recognized Text", systemImage: "text.viewfinder")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(isCopiedText ? "Copied! ✓" : "Copy Text") {
                            PreviewInteraction.copy(recognized, to: .general)
                            isCopiedText = true
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                isCopiedText = false
                            }
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.borderless)
                    }
                    Text(recognized)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
            }

            Divider()

            HStack {
                Text("Resolution: \(imageResolution)  •  Size: \(imageSizeKB)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                HStack(spacing: 6) {
                    Button(action: { zoomScale = max(0.5, zoomScale - 0.25) }) {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    .buttonStyle(.plain)
                    Button(action: { zoomScale = 1.0 }) {
                        Text("\(Int(zoomScale * 100))%")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)
                    Button(action: { zoomScale = min(3.0, zoomScale + 0.25) }) {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor))
        }
    }

    // MARK: - URL Preview
    private var urlPreviewView: some View {
        let text = clip.plainText ?? ""
        let url = URL(string: text)

        return VStack(spacing: 16) {
            Spacer()
            Image(systemName: "globe")
                .font(.system(size: 44))
                .foregroundColor(.accentColor)

            if let host = url?.host {
                Text(host)
                    .font(.title2.bold())
            }

            Text(text)
                .font(.body)
                .textSelection(.enabled)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            if let url {
                Button("Open in Browser") {
                    NSWorkspace.shared.open(url)
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .padding()
    }

    // MARK: - File Preview
    private var filePreviewView: some View {
        let fileURL = fileURLs.first

        return VStack(spacing: 16) {
            Spacer()
            Image(systemName: "doc.fill")
                .font(.system(size: 44))
                .foregroundColor(.accentColor)

            Text(fileURL?.lastPathComponent ?? "File unavailable")
                .font(.title3.bold())

            Text(fileURL?.path ?? "The original file could not be found.")
                .font(.caption)
                .textSelection(.enabled)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button("Show in Finder") {
                if let fileURL {
                    NSWorkspace.shared.activateFileViewerSelecting(fileURLs.isEmpty ? [fileURL] : fileURLs)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(!fileExists)
            Spacer()
        }
        .padding()
    }

    private func loadFileURLsIfNeeded() {
        guard clip.primaryType == .file else { return }
        Task {
            let result = await Task.detached(priority: .utility) {
                let urls = (try? databaseManager.fileURLs(for: clip.id)) ?? []
                return (urls, urls.first.map { FileManager.default.fileExists(atPath: $0.path) } ?? false)
            }.value
            fileURLs = result.0
            fileExists = result.1
        }
    }

    private func loadImageDataIfNeeded() {
        guard clip.primaryType == .image else { return }
        let loadID = UUID()
        imageLoadID = loadID
        Task.detached(priority: .userInitiated) {
            do {
                let payloads = try databaseManager.fetchPayloads(forClipId: clip.id)
                let result = ImagePreviewLoader.load(payloads: payloads) {
                    try databaseManager.loadPayloadData(for: $0)
                }
                await MainActor.run {
                    guard self.imageLoadID == loadID else { return }
                    self.previewImage = result.map { NSImage(cgImage: $0.image, size: $0.size) }
                    self.imageSizeKB = result?.formattedSize ?? ""
                    self.imageResolution = result?.resolution ?? ""
                    self.imageLoadError = result == nil ? "Image preview unavailable" : nil
                }
            } catch {
                ConCopyLogger.storage.error("Failed to load preview image: \(error.localizedDescription, privacy: .private)")
                await MainActor.run {
                    guard self.imageLoadID == loadID else { return }
                    self.imageLoadError = "Image preview unavailable"
                }
            }
        }
    }
}
