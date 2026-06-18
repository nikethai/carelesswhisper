import SwiftUI
import AppKit

// MARK: - HUD Window Controller

/// Manages the floating live-caption overlay window.
///
/// Creates a non-activating panel that floats above other windows,
/// hosting a `HudOverlayView` via `NSHostingView`.
@MainActor
final class HudWindowController: NSObject, ObservableObject {
    // MARK: - Public State

    /// Whether the HUD window is currently visible.
    @Published private(set) var isVisible: Bool = false

    // MARK: - Internal Wiring

    private var window: NSWindow?
    private var hostingView: NSHostingView<AnyView>?
    private weak var viewModel: AppViewModel?

    // Avoid multiple simultaneous presentation requests.
    private var presentationTask: Task<Void, Never>?

    // MARK: - Lifecycle

    /// Creates a controller bound to the given view model.
    /// The HUD is not shown until `present()` is called.
    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        super.init()
    }

    deinit {
        presentationTask?.cancel()
        // Window cleanup must happen on the main actor; NSWindow.orderOut
        // is benign if called after the window is already closed.
        let window = self.window
        Task { @MainActor [window] in
            window?.orderOut(nil)
        }
    }

    // MARK: - Public API

    /// Present the HUD window at the default position (near the top-center of the screen).
    func present() {
        guard !isVisible, let vm = viewModel else { return }

        presentationTask?.cancel()
        presentationTask = Task { [weak self] in
            guard let self else { return }

            if self.window == nil {
                self.window = self.makeWindow(with: vm)
            }

            self.configureWindowPlacement()
            self.window?.orderFrontRegardless()
            self.isVisible = true
        }
    }

    /// Dismiss the HUD window.
    func dismiss() {
        presentationTask?.cancel()
        presentationTask = nil

        window?.orderOut(nil)
        isVisible = false
    }

    /// Toggle visibility.
    func toggle() {
        if isVisible {
            dismiss()
        } else {
            present()
        }
    }

    /// Bring the HUD window to the front without changing visibility.
    func bringToFront() {
        guard isVisible else { return }
        window?.orderFrontRegardless()
    }

    // MARK: - Window Construction

    private func makeWindow(with vm: AppViewModel) -> NSWindow {
        let contentView = HudOverlayView(viewModel: vm) { [weak self] in
            self?.dismiss()
        }

        let hosting = NSHostingView(rootView: AnyView(contentView))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        self.hostingView = hosting

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 120),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isReleasedWhenClosed = false

        window.contentView = hosting

        // Constrain the hosting view to fill the window content area.
        if let contentView = window.contentView {
            NSLayoutConstraint.activate([
                hosting.topAnchor.constraint(equalTo: contentView.topAnchor),
                hosting.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                hosting.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                hosting.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            ])
        }

        return window
    }

    // MARK: - Placement

    private func configureWindowPlacement() {
        guard let window, let screen = NSScreen.main else { return }

        let screenFrame = screen.visibleFrame
        let windowSize = window.frame.size

        // Position near the top-right area of the screen with some inset.
        let originX = screenFrame.maxX - windowSize.width - 24
        let originY = screenFrame.maxY - windowSize.height - 24

        window.setFrameOrigin(NSPoint(x: originX, y: originY))
    }
}
