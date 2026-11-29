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
    public var onRedo: (() -> Void)?
    public var onSnapshot: (() -> Void)?
    public var onErase: (() -> Void)?
    public var onClose: (() -> Void)?

    private let stack = NSStackView()
    private var gripView: NSImageView!
    private var colorButtons: [NSButton] = []
    private var toolButtons: [ChalkTool: NSButton] = [:]
    private var gradientButton: NSButton!
    private var weightButton: NSButton!
    private var highlighterButton: NSButton!
    private var backdropButton: NSButton!
    private var undoButton: NSButton!
    private var redoButton: NSButton!
    private var snapshotButton: NSButton!
    private var eraseButton: NSButton!
    private var closeButton: NSButton!
    private var dragAnchor: CGPoint?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // Pin HUD glass palette to dark appearance so icons remain crisp white in both Light and Dark macOS appearances.
        appearance = NSAppearance(named: .darkAqua)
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
        stack.spacing = 5
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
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

        gripView = NSImageView(image: NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: "Drag") ?? NSImage())
        gripView.contentTintColor = .secondaryLabelColor
        stack.addArrangedSubview(gripView)

        for idx in 0..<5 {
            let btn = makeSwatchButton(index: idx)
            colorButtons.append(btn)
            stack.addArrangedSubview(btn)
        }

        gradientButton = makeIconButton(symbol: "sparkles", action: #selector(handleGradient))
        stack.addArrangedSubview(gradientButton)

        stack.addArrangedSubview(makeDivider())

        for tool in ChalkTool.allCases {
            let btn = makeIconButton(symbol: tool.symbolName, action: #selector(handleTool(_:)))
            btn.tag = ChalkTool.allCases.firstIndex(of: tool) ?? 0
            toolButtons[tool] = btn
            stack.addArrangedSubview(btn)
        }

        stack.addArrangedSubview(makeDivider())

        weightButton = makeIconButton(symbol: "lineweight", action: #selector(handleCycleWeight))
        stack.addArrangedSubview(weightButton)
        highlighterButton = makeIconButton(symbol: "highlighter", action: #selector(handleHighlighter))
        stack.addArrangedSubview(highlighterButton)
        backdropButton = makeIconButton(symbol: "rectangle.on.rectangle.angled", action: #selector(handleBackdrop))
        stack.addArrangedSubview(backdropButton)
        undoButton = makeIconButton(symbol: "arrow.uturn.backward", action: #selector(handleUndo))
        stack.addArrangedSubview(undoButton)
        redoButton = makeIconButton(symbol: "arrow.uturn.forward", action: #selector(handleRedo))
        stack.addArrangedSubview(redoButton)
        snapshotButton = makeIconButton(symbol: "camera", action: #selector(handleSnapshot))
        stack.addArrangedSubview(snapshotButton)

        stack.addArrangedSubview(makeDivider())

        eraseButton = makeIconButton(symbol: "eraser", action: #selector(handleErase))
        stack.addArrangedSubview(eraseButton)
        closeButton = makeIconButton(symbol: "xmark.circle.fill", action: #selector(handleClose))
        stack.addArrangedSubview(closeButton)

        Task { @MainActor [weak self] in
            self?.refreshSwatches()
            self?.refreshTooltips()
        }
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
        btn.layer?.borderColor = NSColor.white.withAlphaComponent(0.65).cgColor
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

    private func makeIconButton(symbol: String, action: Selector) -> NSButton {
        let btn = NSButton(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: symbol)
        btn.bezelStyle = .regularSquare
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 6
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
        div.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.18).cgColor
        div.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            div.widthAnchor.constraint(equalToConstant: 1),
            div.heightAnchor.constraint(equalToConstant: 20)
        ])
        return div
    }

    @MainActor
    public func refreshSwatches(using prefs: BoardPrefs? = nil) {
        let resolvedPrefs = prefs ?? .shared
        for (idx, btn) in colorButtons.enumerated() {
            btn.layer?.backgroundColor = resolvedPrefs.swatchColor(at: idx).cgColor
        }
    }

    @MainActor
    public func refreshTooltips(using registry: HotkeyRegistry? = nil) {
        let resolvedRegistry = registry ?? .shared
        func format(_ baseKey: String, _ action: BoardAction) -> String {
            let base = L10n.text(baseKey)
            if let combo = resolvedRegistry.binding(for: action) {
                return "\(base) (\(combo.displayString))"
            }
            return base
        }

        gripView.toolTip = L10n.text("palette.drag")
        let swatchActions: [BoardAction] = [.swatch1, .swatch2, .swatch3, .swatch4, .swatch5]
        for (idx, btn) in colorButtons.enumerated() where swatchActions.indices.contains(idx) {
            let base = String(format: L10n.text("palette.swatch"), idx + 1)
            if let combo = resolvedRegistry.binding(for: swatchActions[idx]) {
                btn.toolTip = "\(base) (\(combo.displayString))"
            } else {
                btn.toolTip = base
            }
        }
        for (tool, btn) in toolButtons {
            btn.toolTip = tool.dynamicTooltip(using: resolvedRegistry)
        }
        gradientButton.toolTip = format("palette.gradient", .toggleGradient)
        weightButton.toolTip = L10n.text("palette.weight")
        highlighterButton.toolTip = format("palette.highlighter", .toggleHighlighter)
        backdropButton.toolTip = format("palette.backdrop", .toggleWhiteboard)
        undoButton.toolTip = format("palette.undo", .undo)
        redoButton.toolTip = format("palette.redo", .redo)
        snapshotButton.toolTip = format("palette.snapshot", .saveSnapshot)
        eraseButton.toolTip = format("palette.erase", .eraseAll)
        closeButton.toolTip = L10n.text("palette.stop")
    }

    public func updateSelection(
        tool: ChalkTool,
        selectedSwatchIndex: Int? = nil,
        gradientActive: Bool,
        highlighterActive: Bool = false,
        backdropActive: Bool = false
    ) {
        for (idx, btn) in colorButtons.enumerated() {
            let isSelected = (!gradientActive && selectedSwatchIndex == idx)
            btn.layer?.borderWidth = isSelected ? 2.8 : 1.6
            btn.layer?.borderColor = isSelected
                ? NSColor.white.cgColor
                : NSColor.white.withAlphaComponent(0.55).cgColor
        }
        for (t, btn) in toolButtons {
            let active = (t == tool)
            btn.layer?.backgroundColor = active ? NSColor.controlAccentColor.withAlphaComponent(0.32).cgColor : NSColor.clear.cgColor
            btn.contentTintColor = active ? .controlAccentColor : .white
        }
        gradientButton.layer?.backgroundColor = gradientActive ? NSColor.controlAccentColor.withAlphaComponent(0.32).cgColor : NSColor.clear.cgColor
        gradientButton.contentTintColor = gradientActive ? .controlAccentColor : .white

        highlighterButton.layer?.backgroundColor = highlighterActive ? NSColor.systemYellow.withAlphaComponent(0.32).cgColor : NSColor.clear.cgColor
        highlighterButton.contentTintColor = highlighterActive ? .systemYellow : .white

        backdropButton.layer?.backgroundColor = backdropActive ? NSColor.controlAccentColor.withAlphaComponent(0.32).cgColor : NSColor.clear.cgColor
        backdropButton.contentTintColor = backdropActive ? .controlAccentColor : .white

        for btn in [weightButton, undoButton, redoButton, snapshotButton, eraseButton, closeButton] {
            btn?.contentTintColor = .white
        }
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
    @objc private func handleRedo() { onRedo?() }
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
        nextOrigin.x = min(max(8, nextOrigin.x), max(8, superview.bounds.width - frame.width - 8))
        nextOrigin.y = min(max(8, nextOrigin.y), max(8, superview.bounds.height - frame.height - 8))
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
                        Text(L10n.text("tip.shift"))
                        Text(L10n.text("tip.option"))
                        Text(L10n.text("tip.control"))
                        Text(L10n.text("tip.command"))
                        Text(L10n.text("tip.esc"))
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(width: 360, height: 460)
    }
}
