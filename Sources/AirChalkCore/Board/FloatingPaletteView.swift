import AppKit
import SwiftUI

public final class FloatingPaletteView: NSView {
    public var onSelectTool: ((ChalkTool) -> Void)?
    public var onSelectColorIndex: ((Int) -> Void)?
    public var onToggleGradient: (() -> Void)?
    public var onCycleStrokeWidth: (() -> Void)?
    public var onToggleHighlighter: (() -> Void)?
    public var onCycleBackdrop: (() -> Void)?
    public var onUndo: (() -> Void)?
    public var onSnapshot: (() -> Void)?
    public var onErase: (() -> Void)?
    public var onClose: (() -> Void)?

    private let stack = NSStackView()
    private var colorButtons: [NSButton] = []
    private var toolButtons: [ChalkTool: NSButton] = [:]
    private var gradientButton: NSButton!
    private var highlighterButton: NSButton!
    private var backdropButton: NSButton!
    private var dragAnchor: CGPoint?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        buildUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Unsupported") }

    private func buildUI() {
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.28
        layer?.shadowRadius = 12
        layer?.shadowOffset = CGSize(width: 0, height: -4)

        let backdrop = NSVisualEffectView()
        backdrop.material = .hudWindow
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = 14
        backdrop.layer?.masksToBounds = true
        backdrop.layer?.borderWidth = 1
        backdrop.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backdrop)

        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(stack)

        NSLayoutConstraint.activate([
            backdrop.leadingAnchor.constraint(equalTo: leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: trailingAnchor),
            backdrop.topAnchor.constraint(equalTo: topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            stack.topAnchor.constraint(equalTo: backdrop.topAnchor),
            stack.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor)
        ])

        let grip = NSImageView(image: NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: "Drag") ?? NSImage())
        grip.contentTintColor = .secondaryLabelColor
        grip.toolTip = L10n.text("palette.drag")
        stack.addArrangedSubview(grip)

        for idx in 0..<5 {
            let btn = makeSwatchButton(index: idx)
            colorButtons.append(btn)
            stack.addArrangedSubview(btn)
        }

        gradientButton = makeIconButton(symbol: "sparkles", tooltip: L10n.text("palette.gradient"), action: #selector(handleGradient))
        stack.addArrangedSubview(gradientButton)

        stack.addArrangedSubview(makeDivider())

        for tool in ChalkTool.allCases {
            let btn = makeIconButton(symbol: tool.symbolName, tooltip: tool.tooltipWithShortcut, action: #selector(handleTool(_:)))
            btn.tag = ChalkTool.allCases.firstIndex(of: tool) ?? 0
            toolButtons[tool] = btn
            stack.addArrangedSubview(btn)
        }

        stack.addArrangedSubview(makeDivider())

        stack.addArrangedSubview(makeIconButton(symbol: "lineweight", tooltip: L10n.text("palette.weight"), action: #selector(handleCycleWeight)))
        highlighterButton = makeIconButton(symbol: "highlighter", tooltip: L10n.text("palette.highlighter"), action: #selector(handleHighlighter))
        stack.addArrangedSubview(highlighterButton)
        backdropButton = makeIconButton(symbol: "rectangle.on.rectangle.angled", tooltip: L10n.text("palette.backdrop"), action: #selector(handleBackdrop))
        stack.addArrangedSubview(backdropButton)
        stack.addArrangedSubview(makeIconButton(symbol: "arrow.uturn.backward", tooltip: L10n.text("palette.undo"), action: #selector(handleUndo)))
        stack.addArrangedSubview(makeIconButton(symbol: "camera", tooltip: L10n.text("palette.snapshot"), action: #selector(handleSnapshot)))

        stack.addArrangedSubview(makeDivider())

        stack.addArrangedSubview(makeIconButton(symbol: "eraser", tooltip: L10n.text("palette.erase"), action: #selector(handleErase)))
        stack.addArrangedSubview(makeIconButton(symbol: "xmark.circle.fill", tooltip: L10n.text("palette.stop"), action: #selector(handleClose)))

        refreshSwatches()
        layoutSubtreeIfNeeded()
        setFrameSize(stack.fittingSize)
    }

    private func makeSwatchButton(index: Int) -> NSButton {
        let btn = NSButton(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        btn.title = ""
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 11
        btn.layer?.borderWidth = 2
        btn.layer?.borderColor = NSColor.white.withAlphaComponent(0.7).cgColor
        btn.tag = index
        btn.target = self
        btn.action = #selector(handleSwatch(_:))
        btn.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            btn.widthAnchor.constraint(equalToConstant: 22),
            btn.heightAnchor.constraint(equalToConstant: 22)
        ])
        return btn
    }

    private func makeIconButton(symbol: String, tooltip: String, action: Selector) -> NSButton {
        let btn = NSButton(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)
        btn.bezelStyle = .regularSquare
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 6
        btn.toolTip = tooltip
        btn.target = self
        btn.action = action
        btn.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            btn.widthAnchor.constraint(equalToConstant: 28),
            btn.heightAnchor.constraint(equalToConstant: 28)
        ])
        return btn
    }

    private func makeDivider() -> NSView {
        let div = NSView()
        div.wantsLayer = true
        div.layer?.backgroundColor = NSColor.separatorColor.cgColor
        div.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            div.widthAnchor.constraint(equalToConstant: 1),
            div.heightAnchor.constraint(equalToConstant: 20)
        ])
        return div
    }

    @MainActor
    public func refreshSwatches() {
        let prefs = BoardPrefs.shared
        for (idx, btn) in colorButtons.enumerated() {
            btn.layer?.backgroundColor = prefs.swatchColor(at: idx).cgColor
        }
    }

    public func updateSelection(
        tool: ChalkTool,
        gradientActive: Bool,
        highlighterActive: Bool = false,
        backdropActive: Bool = false
    ) {
        for (t, btn) in toolButtons {
            let active = (t == tool)
            btn.layer?.backgroundColor = active ? NSColor.controlAccentColor.withAlphaComponent(0.28).cgColor : NSColor.clear.cgColor
            btn.contentTintColor = active ? .controlAccentColor : .labelColor
        }
        gradientButton.layer?.backgroundColor = gradientActive ? NSColor.controlAccentColor.withAlphaComponent(0.28).cgColor : NSColor.clear.cgColor
        gradientButton.contentTintColor = gradientActive ? .controlAccentColor : .labelColor

        highlighterButton.layer?.backgroundColor = highlighterActive ? NSColor.systemYellow.withAlphaComponent(0.28).cgColor : NSColor.clear.cgColor
        highlighterButton.contentTintColor = highlighterActive ? .systemYellow : .labelColor

        backdropButton.layer?.backgroundColor = backdropActive ? NSColor.controlAccentColor.withAlphaComponent(0.28).cgColor : NSColor.clear.cgColor
        backdropButton.contentTintColor = backdropActive ? .controlAccentColor : .labelColor
    }

    @objc private func handleSwatch(_ sender: NSButton) { onSelectColorIndex?(sender.tag) }
    @objc private func handleGradient() { onToggleGradient?() }
    @objc private func handleTool(_ sender: NSButton) {
        let all = ChalkTool.allCases
        if all.indices.contains(sender.tag) { onSelectTool?(all[sender.tag]) }
    }
    @objc private func handleCycleWeight() { onCycleStrokeWidth?() }
    @objc private func handleHighlighter() { onToggleHighlighter?() }
    @objc private func handleBackdrop() { onCycleBackdrop?() }
    @objc private func handleUndo() { onUndo?() }
    @objc private func handleSnapshot() { onSnapshot?() }
    @objc private func handleErase() { onErase?() }
    @objc private func handleClose() { onClose?() }

    public override func mouseDown(with event: NSEvent) {
        dragAnchor = event.locationInWindow
    }

    public override func mouseDragged(with event: NSEvent) {
        guard let anchor = dragAnchor, let superview else { return }
        let current = event.locationInWindow
        let dx = current.x - anchor.x
        let dy = current.y - anchor.y
        var nextOrigin = CGPoint(x: frame.origin.x + dx, y: frame.origin.y + dy)
        nextOrigin.x = min(max(8, nextOrigin.x), superview.bounds.width - frame.width - 8)
        nextOrigin.y = min(max(8, nextOrigin.y), superview.bounds.height - frame.height - 8)
        setFrameOrigin(nextOrigin)
        dragAnchor = current
    }

    public override func mouseUp(with event: NSEvent) {
        dragAnchor = nil
    }
}

public final class CursorToolBadgeView: NSView {
    private let iconView = NSImageView()
    private let dotView = NSView()

    public override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: 32, height: 32))
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.65).cgColor
        layer?.borderWidth = 1.5
        layer?.borderColor = NSColor.white.withAlphaComponent(0.8).cgColor

        iconView.frame = NSRect(x: 7, y: 7, width: 18, height: 18)
        iconView.contentTintColor = .white
        addSubview(iconView)

        dotView.frame = NSRect(x: 22, y: 2, width: 8, height: 8)
        dotView.wantsLayer = true
        dotView.layer?.cornerRadius = 4
        addSubview(dotView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Unsupported") }

    public func update(tool: ChalkTool, color: NSColor, isGradient: Bool) {
        iconView.image = NSImage(systemSymbolName: tool.symbolName, accessibilityDescription: tool.label)
        dotView.layer?.backgroundColor = isGradient ? NSColor.systemPink.cgColor : color.cgColor
    }
}

public struct KeybindingCheatsheetView: View {
    @ObservedObject private var registry = HotkeyRegistry.shared

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("cheatsheet.title"))
                .font(.title3.bold())
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(BoardAction.allCases, id: \.self) { action in
                        HStack {
                            Text(action.title)
                                .font(.system(size: 13))
                            Spacer()
                            Text(registry.binding(for: action)?.displayString ?? "—")
                                .font(.system(size: 12, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.15))
                                .cornerRadius(4)
                        }
                    }
                    Divider().padding(.vertical, 4)
                    Group {
                        Text("• Hold ⇧ while drawing: straight line / square / circle")
                        Text("• Hold ⌥ while drawing rect/circle: semi-transparent fill")
                        Text("• Hold ⌃ while drawing: toggle auto-fade")
                        Text("• Hold ⌘: select, drag, copy/paste or delete items")
                        Text("• Press Esc: exit text editing")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
        .padding(16)
        .frame(width: 360, height: 460)
    }
}
