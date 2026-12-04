import AppKit
import ConCopyCore
import SwiftUI
// Older SDKs do not annotate the analysis returned by VisionKit as Sendable.
@preconcurrency import VisionKit

@MainActor
final class PreviewInteraction {
    weak var view: NSView?
    weak var overlay: ImageAnalysisOverlayView?

    var hasSelection: Bool { overlay?.hasActiveTextSelection == true }

    @discardableResult
    func copySelection(to pasteboard: NSPasteboard = .general) -> Bool {
        guard let text = overlay?.selectedText, !text.isEmpty else { return false }
        Self.copy(text, to: pasteboard)
        return true
    }

    static func copy(_ text: String, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString("1", forType: PasteInjector.internalPasteMarker)
        pasteboard.setString(text, forType: .string)
    }

    static func navigationKey(_ event: NSEvent, selecting: Bool) -> UInt16? {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard modifiers.isEmpty else { return nil }
        if event.keyCode == 53 { return 53 }
        guard !selecting, [124, 125, 126].contains(event.keyCode) else { return nil }
        return event.keyCode
    }
}

struct LiveTextImagePreview: NSViewRepresentable {
    let image: NSImage
    let zoom: CGFloat
    let interaction: PreviewInteraction

    func makeNSView(context: Context) -> LiveTextScrollView {
        let view = LiveTextScrollView(image: image)
        interaction.overlay = view.overlay
        return view
    }

    func updateNSView(_ view: LiveTextScrollView, context: Context) {
        view.zoom = zoom
        view.needsLayout = true
    }

    static func dismantleNSView(_ view: LiveTextScrollView, coordinator: ()) {
        view.analysisTask?.cancel()
        view.overlay.analysis = nil
    }
}

@MainActor
final class LiveTextScrollView: NSScrollView, ImageAnalysisOverlayViewDelegate {
    let imageView = NSImageView()
    let overlay = ImageAnalysisOverlayView()
    var zoom: CGFloat = 1
    var analysisTask: Task<Void, Never>?

    init(image: NSImage, analyze: Bool = true) {
        super.init(frame: .zero)
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        drawsBackground = false
        imageView.image = image
        imageView.imageScaling = .scaleAxesIndependently
        let canvas = NSView()
        documentView = canvas
        canvas.addSubview(imageView)
        overlay.trackingImageView = imageView
        overlay.preferredInteractionTypes = .textSelection
        overlay.delegate = self
        imageView.addSubview(overlay)
        guard analyze, ImageAnalyzer.isSupported else { return }
        analysisTask = Task { [weak self] in
            do {
                let analysis = try await ImageAnalyzer().analyze(image, orientation: .up, configuration: .init([.text]))
                guard !Task.isCancelled else { return }
                self?.overlay.analysis = analysis
            } catch {
                // The stored OCR remains available when Live Text is unsupported or fails.
            }
        }
    }

    required init?(coder: NSCoder) { return nil }

    static func imageFrame(image: NSSize, viewport: NSSize, zoom: CGFloat) -> NSRect {
        guard image.width > 0, image.height > 0 else { return .zero }
        let scale = min(max(1, viewport.width) / image.width, max(1, viewport.height) / image.height) * zoom
        let size = NSSize(width: image.width * scale, height: image.height * scale)
        return NSRect(origin: NSPoint(x: max(0, (viewport.width - size.width) / 2), y: max(0, (viewport.height - size.height) / 2)), size: size)
    }

    override func layout() {
        super.layout()
        guard let image = imageView.image else { return }
        let viewport = contentSize
        let rect = Self.imageFrame(image: image.size, viewport: viewport, zoom: zoom)
        // A separate canvas keeps the image centered while giving zoomed images real scroll bounds.
        documentView?.setFrameSize(NSSize(width: max(viewport.width, rect.maxX), height: max(viewport.height, rect.maxY)))
        imageView.frame = rect
        overlay.frame = imageView.bounds
        overlay.setContentsRectNeedsUpdate()
    }

    func overlayView(_ overlayView: ImageAnalysisOverlayView, updatedMenuFor menu: NSMenu, for event: NSEvent, at point: NSPoint) -> NSMenu {
        replaceCopy(in: menu)
        return menu
    }

    private func replaceCopy(in menu: NSMenu) {
        for item in menu.items {
            if item.action == #selector(NSText.copy(_:)) {
                item.target = self
                item.action = #selector(copySelectedText(_:))
            }
            if let submenu = item.submenu { replaceCopy(in: submenu) }
        }
    }

    @objc private func copySelectedText(_ sender: Any?) {
        guard !overlay.selectedText.isEmpty else { return }
        PreviewInteraction.copy(overlay.selectedText, to: .general)
    }
}

struct PreviewWindowReader: NSViewRepresentable {
    let interaction: PreviewInteraction
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        interaction.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}
