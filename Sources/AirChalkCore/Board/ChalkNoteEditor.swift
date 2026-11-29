import AppKit

public final class ChalkNoteEditor: NSTextView {
    public var onRequestExit: (() -> Void)?
    public var onRequestReedit: ((ChalkNoteEditor) -> Void)?
    public var onBoundsChanged: (() -> Void)?

    public var noteColor: NSColor = .systemRed {
        didSet { resolvedRandomColor = nil }
    }
    public var useRandomGradientText: Bool = false {
        didSet {
            if useRandomGradientText && resolvedRandomColor == nil {
                resolvedRandomColor = GradientPalette.presets.randomElement()?.first
            } else if !useRandomGradientText {
                resolvedRandomColor = nil
            }
        }
    }
    public var noteFontSize: CGFloat = 28.0
    public var showPlaceholderHint: Bool = true
    public var isEditingLocked: Bool = false
    public var preEditSnapshotText: String?

    private var resolvedRandomColor: NSColor?
    private var anchorTopY: CGFloat = 0
    private var isResizingInternally = false

    public static var placeholderText: String { L10n.text("note.placeholder") }

    public override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        commonConfigure()
    }

    public convenience init(origin: CGPoint, fontSize: CGFloat, color: NSColor, randomColor: Bool, maxWidth: CGFloat, showHint: Bool) {
        let clampedMaxWidth = max(180, maxWidth)
        let container = NSTextContainer(size: NSSize(width: clampedMaxWidth, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = false
        let layoutManager = NSLayoutManager()
        let storage = NSTextStorage()
        storage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(container)

        let initialHeight = fontSize * 1.6
        let topY = origin.y + initialHeight * 0.5
        let initialRect = NSRect(x: origin.x, y: topY - initialHeight, width: min(clampedMaxWidth, 360), height: initialHeight)
        self.init(frame: initialRect, textContainer: container)
        self.anchorTopY = topY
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
        isVerticallyResizable = false
        isHorizontallyResizable = false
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
        let effectiveColor: NSColor
        if useRandomGradientText {
            if resolvedRandomColor == nil {
                resolvedRandomColor = GradientPalette.presets.randomElement()?.first
            }
            effectiveColor = resolvedRandomColor ?? noteColor
        } else {
            effectiveColor = noteColor
        }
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
        if string.isEmpty && showPlaceholderHint && BoardPrefs.shared.showNoteHint {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: resolvedFont(),
                .foregroundColor: (textColor ?? noteColor).withAlphaComponent(0.45)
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

    public override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        if !isResizingInternally {
            anchorTopY = newOrigin.y + frame.height
        }
    }

    public func resizeToFitContent() {
        guard let layoutManager, let textContainer else { return }
        layoutManager.ensureLayout(for: textContainer)
        let used = layoutManager.usedRect(for: textContainer)
        let targetWidth = max(140, ceil(used.width) + textContainerInset.width * 2 + 16)
        let targetHeight = max(noteFontSize * 1.5, ceil(used.height) + textContainerInset.height * 2 + 8)
        let topY = anchorTopY > 0 ? anchorTopY : (frame.origin.y + frame.height)
        var nextOrigin = NSPoint(x: frame.origin.x, y: topY - targetHeight)
        if let bounds = superview?.bounds, bounds.width > 40, bounds.height > 40 {
            nextOrigin.x = min(max(8, nextOrigin.x), max(8, bounds.width - targetWidth - 8))
            nextOrigin.y = min(max(8, nextOrigin.y), max(8, bounds.height - targetHeight - 8))
        }
        isResizingInternally = true
        setFrameSize(NSSize(width: targetWidth, height: targetHeight))
        super.setFrameOrigin(nextOrigin)
        anchorTopY = nextOrigin.y + targetHeight
        isResizingInternally = false
        onBoundsChanged?()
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

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let chars = event.charactersIgnoringModifiers?.lowercased() {
            switch chars {
            case "a": selectAll(nil); return true
            case "c": copy(nil); return true
            case "v": paste(nil); return true
            case "x": cut(nil); return true
            case "z": undoManager?.undo(); return true
            default: break
            }
        } else if flags == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "z" {
            undoManager?.redo()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    public override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            nextResponder?.mouseDown(with: event)
            return
        }
        if event.clickCount >= 2 {
            preEditSnapshotText = string
            isEditingLocked = false
            onRequestReedit?(self)
            super.mouseDown(with: event)
            return
        }
        if isEditingLocked {
            window?.makeFirstResponder(nil)
            return
        }
        super.mouseDown(with: event)
    }

    public override func mouseDragged(with event: NSEvent) {
        if event.modifierFlags.contains(.command) || isEditingLocked {
            nextResponder?.mouseDragged(with: event)
            return
        }
        super.mouseDragged(with: event)
    }

    public override func mouseUp(with event: NSEvent) {
        if event.modifierFlags.contains(.command) || isEditingLocked {
            nextResponder?.mouseUp(with: event)
            return
        }
        super.mouseUp(with: event)
    }
}
