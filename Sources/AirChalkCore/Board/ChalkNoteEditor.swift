import AppKit

public final class ChalkNoteEditor: NSTextView {
    public var onRequestExit: (() -> Void)?
    public var onRequestReedit: ((ChalkNoteEditor) -> Void)?
    public var onCommitEditing: ((ChalkNoteEditor) -> Void)?
    public var onDragMoved: ((NSEvent, ChalkNoteEditor) -> Void)?
    public var onDragEnded: ((NSEvent, ChalkNoteEditor) -> Void)?

    public var noteColor: NSColor = .systemRed
    public var useRandomGradientText: Bool = false
    public var noteFontSize: CGFloat = 28.0
    public var showPlaceholderHint: Bool = true
    public var isEditingLocked: Bool = false
    public var registeredInUndo: Bool = false

    private var dragOrigin: CGPoint?

    public static var placeholderText: String { L10n.text("note.placeholder") }

    public override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        commonConfigure()
    }

    public convenience init(origin: CGPoint, fontSize: CGFloat, color: NSColor, randomColor: Bool, maxWidth: CGFloat, showHint: Bool) {
        let container = NSTextContainer(size: NSSize(width: maxWidth, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = false
        let layoutManager = NSLayoutManager()
        let storage = NSTextStorage()
        storage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(container)

        let initialRect = NSRect(x: origin.x, y: origin.y - fontSize * 1.4, width: max(180, min(maxWidth, 360)), height: fontSize * 1.6)
        self.init(frame: initialRect, textContainer: container)
        self.noteFontSize = fontSize
        self.noteColor = color
        self.useRandomGradientText = randomColor
        self.showPlaceholderHint = showHint
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Unsupported") }

    private func commonConfigure() {
        drawsBackground = false
        wantsLayer = true
        isRichText = false
        allowsUndo = true
        isVerticallyResizable = true
        isHorizontallyResizable = true
        autoresizingMask = []
        textContainerInset = NSSize(width: 8, height: 6)
        insertionPointColor = .white
    }

    public func resolvedFont() -> NSFont {
        let family = BoardPrefs.shared.noteFontFamily
        if !family.isEmpty, let custom = NSFont(name: family, size: noteFontSize) {
            return custom
        }
        return NSFont.systemFont(ofSize: noteFontSize, weight: .semibold)
    }

    public func applyStyle() {
        let font = resolvedFont()
        self.font = font
        let effectiveColor = useRandomGradientText ? (GradientPalette.presets.randomElement()?.first ?? noteColor) : noteColor
        self.textColor = effectiveColor
        self.insertionPointColor = effectiveColor
        if BoardPrefs.shared.noteBackdropEnabled {
            layer?.backgroundColor = NSColor.black.withAlphaComponent(0.58).cgColor
            layer?.cornerRadius = 8
            layer?.borderWidth = 1
            layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            layer?.cornerRadius = 0
            layer?.borderWidth = 0
        }
        needsDisplay = true
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && showPlaceholderHint {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: resolvedFont(),
                .foregroundColor: noteColor.withAlphaComponent(0.45)
            ]
            NSAttributedString(string: Self.placeholderText, attributes: attrs)
                .draw(at: NSPoint(x: textContainerInset.width + 4, y: textContainerInset.height))
        }
    }

    public override func didChangeText() {
        super.didChangeText()
        resizeToFitContent()
        needsDisplay = true
    }

    public func resizeToFitContent() {
        guard let layoutManager, let textContainer else { return }
        layoutManager.ensureLayout(for: textContainer)
        let used = layoutManager.usedRect(for: textContainer)
        let targetWidth = max(140, ceil(used.width) + textContainerInset.width * 2 + 16)
        let targetHeight = max(noteFontSize * 1.5, ceil(used.height) + textContainerInset.height * 2 + 8)
        setFrameSize(NSSize(width: targetWidth, height: targetHeight))
    }

    public override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onRequestExit?()
            return
        }
        super.keyDown(with: event)
    }

    public override func scrollWheel(with event: NSEvent) {
        let delta = event.scrollingDeltaY
        guard abs(delta) > 0.2 else { return }
        noteFontSize = min(max(noteFontSize + (delta > 0 ? 2 : -2), 12), 120)
        applyStyle()
        resizeToFitContent()
    }

    public override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 && !event.modifierFlags.contains(.command) {
            isEditingLocked = false
            onRequestReedit?(self)
            super.mouseDown(with: event)
            return
        }
        if event.modifierFlags.contains(.command) || isEditingLocked {
            dragOrigin = event.locationInWindow
            return
        }
        super.mouseDown(with: event)
    }

    public override func mouseDragged(with event: NSEvent) {
        if dragOrigin != nil {
            onDragMoved?(event, self)
            return
        }
        super.mouseDragged(with: event)
    }

    public override func mouseUp(with event: NSEvent) {
        if dragOrigin != nil {
            dragOrigin = nil
            onDragEnded?(event, self)
            return
        }
        super.mouseUp(with: event)
    }
}
