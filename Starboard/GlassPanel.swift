import AppKit
import StarboardKit
import StarboardUI
import SwiftUI

/// One account as the app shows it: its settings, its numbers, and where to load them from.
@MainActor
@Observable
final class PanelModel {
    var settings: PanelSettings {
        didSet { onChange?(settings) }
    }
    private(set) var state: AccountState = .unconfigured

    private let loader: AccountLoader
    private var isLoading = false

    var onChange: (@MainActor (PanelSettings) -> Void)?
    /// Called once the account has been loaded: how many rows there are decides how tall the panel is.
    var onLoad: (@MainActor () -> Void)?
    var onEdit: (@MainActor () -> Void)?
    var onAdd: (@MainActor () -> Void)?
    var onRemove: (@MainActor () -> Void)?
    var onMove: (@MainActor (CGFloat, CGFloat) -> Void)?
    /// Runs when a repository is opened from the panel, with the account it belongs to: another panel
    /// showing the same account shows the same news.
    var onAcknowledge: (@MainActor (String) -> Void)?

    init(settings: PanelSettings, loader: AccountLoader) {
        self.settings = settings
        self.loader = loader
    }

    /// Asks GitHub for the account, unless an earlier ask is still on its way.
    func reload() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        state = await loader.state(username: settings.username)
        onLoad?()
    }

    /// A repository was opened from the panel, so what it has gained has been seen. It stays seen
    /// through later refreshes and launches.
    func acknowledge(_ repo: Repo) {
        guard case .ready(var snapshot, let isStale) = state else { return }
        snapshot.acknowledge(repo)
        loader.acknowledge(repo, username: snapshot.username)
        withAnimation(.snappy) { state = .ready(snapshot, isStale: isStale) }
        onAcknowledge?(snapshot.username)
    }

    /// Takes the news that was seen on another panel showing the same account.
    func takeSeen(ifAccount username: String) {
        guard case .ready(var snapshot, let isStale) = state, snapshot.username == username,
              let seen = loader.seenCounts(username: username) else { return }
        snapshot.seen = AccountSnapshot.carrying(seen, into: snapshot.repos)
        withAnimation(.snappy) { state = .ready(snapshot, isStale: isStale) }
    }
}

/// What a glass panel shows: the account laid out as a system widget would be, in a panel's size.
struct PanelContent: View {
    let model: PanelModel

    var body: some View {
        RepoWidgetView(
            state: model.state,
            selection: model.settings.selection,
            family: model.settings.size.family,
            editHint: Strings.panelEditHint,
            onAcknowledge: { model.acknowledge($0) }
        )
        .padding(RepoWidgetView.contentMargin)
        // The panel's window sets the size, and the content fills it.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contextMenu { menu }
    }

    @ViewBuilder
    private var menu: some View {
        Button(Strings.menuEdit) { model.onEdit?() }
        Menu(Strings.menuSize) {
            ForEach(PanelSettings.Size.allCases, id: \.self) { size in
                Button(Strings.panelSize(size)) { model.settings.size = size }
            }
        }
        // A place to fall back on for anyone for whom dragging the panel does not work.
        Menu(Strings.menuMove) {
            Button(Strings.menuMoveUp) { model.onMove?(0, 10) }
            Button(Strings.menuMoveDown) { model.onMove?(0, -10) }
            Button(Strings.menuMoveLeft) { model.onMove?(-10, 0) }
            Button(Strings.menuMoveRight) { model.onMove?(10, 0) }
        }
        Button(Strings.menuRefresh) { Task { await model.reload() } }
        Button(Strings.menuNewPanel) { model.onAdd?() }
        Divider()
        Button(Strings.menuRemovePanel, role: .destructive) { model.onRemove?() }
    }
}

/// The panel is never the key window, so it has to take the first click it is given.
final class PanelHostingView: NSHostingView<PanelContent> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

/// One account on the desktop, on Liquid Glass, at the depth of the desktop.
@MainActor
final class GlassPanel {
    private static let cornerRadius: CGFloat = 22

    let model: PanelModel
    let window: NSPanel
    /// False for a panel that has never been moved, and so still sits where it was first put.
    private(set) var hadPlace = false

    /// The name the panel's position is saved under.
    let autosaveName: String

    init(model: PanelModel) {
        self.model = model
        // The size of a panel with nothing to list yet. Once its rows are loaded, `fit` takes over.
        let size = model.settings.size.pointSize
        let host = PanelHostingView(rootView: PanelContent(model: model))
        let window = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        // Just above the wallpaper, with the desktop's own widgets, and left alone by Mission Control.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.isExcludedFromWindowsMenu = true
        window.animationBehavior = .none
        window.becomesKeyOnlyIfNeeded = true
        window.contentView = Self.surface(wrapping: host, size: size)
        self.window = window
        autosaveName = "panel.\(model.settings.id.uuidString)"

        place()
        window.orderFrontRegardless()
    }

    /// Liquid Glass where the system has it; a blurred, rounded panel before that.
    private static func surface(wrapping content: NSView, size: CGSize) -> NSView {
        let frame = NSRect(origin: .zero, size: size)
        content.frame = frame
        content.autoresizingMask = [.width, .height]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: frame)
            glass.cornerRadius = cornerRadius
            glass.contentView = content
            return glass
        }
        let effect = NSVisualEffectView(frame: frame)
        effect.blendingMode = .behindWindow
        effect.material = .popover
        effect.state = .active
        effect.maskImage = roundedMask
        effect.addSubview(content)
        return effect
    }

    /// A rounded rectangle stretched to the panel's size, for rounding the blur before Liquid Glass.
    private static let roundedMask: NSImage = {
        let side = cornerRadius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        mask.resizingMode = .stretch
        return mask
    }()

    /// A panel keeps the place it was dragged to; a new one starts at the top right of the screen.
    private func place() {
        let key = "NSWindow Frame \(autosaveName)"
        hadPlace = UserDefaults.standard.object(forKey: key) != nil
        window.setFrameAutosaveName(autosaveName)
        guard !hadPlace, let screen = NSScreen.screens.first else { return }
        let size = model.settings.size.pointSize
        let usable = screen.visibleFrame
        window.setFrameOrigin(NSPoint(x: usable.maxX - size.width - 16, y: usable.maxY - size.height - 12))
    }

    /// Keeps the top left corner where it is, so a panel hangs from where it was put.
    func fit() {
        let size = RepoWidgetView.panelSize(
            for: model.state,
            selection: model.settings.selection,
            family: model.settings.size.family
        )
        let top = window.frame.maxY
        let left = window.frame.minX
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: left, y: top - size.height))
        window.saveFrame(usingName: autosaveName)
    }

    func move(dx: CGFloat, dy: CGFloat) {
        var frame = window.frame
        frame.origin.x += dx
        frame.origin.y += dy
        window.setFrame(window.constrainFrameRect(frame, to: nil), display: true)
        window.saveFrame(usingName: autosaveName)
    }

    func close() {
        window.close()
        // A panel that is removed must not come back where it used to be.
        UserDefaults.standard.removeObject(forKey: "NSWindow Frame \(autosaveName)")
    }
}
