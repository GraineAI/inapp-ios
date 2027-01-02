#if os(iOS)
import SwiftUI
import UIKit

/**
 * OVER THE WHOLE WINDOW, FOR A BAR IN A VIEW THAT ENDS WHERE THE BAR DOES.
 * Compose Multiplatform cuts a hosted view to its place, and a UIKit view
 * hears no touch outside itself; the bigger chat window (GraineChatSizes.swift),
 * which the bar draws in its own overlay, would be cut to the bar's strip, or
 * drawn and deaf. There it is drawn from here instead: a plain view on the
 * bar's window, above the app's, and not a presented screen, for the reason
 * given in GraineChatSizes.swift.
 *
 * It takes the touches inside `takes` and leaves every other one to the app.
 * It is made the first time it has something to show, and goes with the bar.
 */
struct GraineWindowLayer: UIViewRepresentable {
    /// There is something to show.
    let shows: Bool
    /// Where that takes touches, in the window's points: asked at each touch, as an iPad turned on its side moves it.
    let takes: () -> CGRect?
    /// What it draws. With false, the same and nothing shown yet: what comes next is then seen arriving.
    let content: (_ shown: Bool) -> AnyView

    func makeCoordinator() -> Layer { Layer() }

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor(frame: .zero)
        anchor.isUserInteractionEnabled = false
        anchor.onWindow = { [layer = context.coordinator] in layer.stand(on: $0) }
        return anchor
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        let (scheme, direction) = (context.environment.colorScheme, context.environment.layoutDirection)
        context.coordinator.draw(shows, takes: takes) { shown in
            AnyView(content(shown).environment(\.colorScheme, scheme).environment(\.layoutDirection, direction))
        }
    }

    static func dismantleUIView(_ anchor: Anchor, coordinator: Layer) {
        coordinator.stand(on: nil)
    }

    /// The bar's place in the app: which window it is in, and when it leaves it.
    final class Anchor: UIView {
        var onWindow: ((UIWindow?) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindow?(window)
        }
    }

    final class Layer {
        private weak var window: UIWindow?
        private var room: Room?
        private var host: UIHostingController<AnyView>?
        private var shows = false
        private var takes: () -> CGRect? = { nil }
        private var content: ((Bool) -> AnyView)?

        deinit {
            room?.removeFromSuperview()
        }

        /// The bar came to a window, or left the one it was in (nil).
        func stand(on window: UIWindow?) {
            self.window = window
            guard let window = window else { room?.removeFromSuperview(); return }
            if let room = room { room.cover(window) } else { arrive() }
        }

        func draw(_ shows: Bool, takes: @escaping () -> CGRect?, _ content: @escaping (Bool) -> AnyView) {
            let arriving = shows && !self.shows
            (self.shows, self.takes, self.content) = (shows, takes, content)
            guard let room = room else { arrive(); return }
            if arriving { room.superview?.bringSubviewToFront(room) }
            room.takes = shows ? takes : nil
            redraw()
        }

        private func arrive() {
            guard shows, let window = window, let content = content else { return }
            let host = UIHostingController(rootView: content(false))
            host.view.backgroundColor = .clear
            let room = Room(host.view)
            room.takes = takes
            // The sizes inside are the window's: drawn again when it turns.
            room.onResize = { [weak self] in self?.redraw() }
            room.cover(window)
            (self.host, self.room) = (host, room)
            DispatchQueue.main.async { [weak self] in self?.redraw() }
        }

        private func redraw() {
            if let content = content { host?.rootView = content(true) }
        }
    }

    /// The layer itself: as big as the window, and there for a touch only where it shows something.
    final class Room: UIView {
        var onResize: (() -> Void)?
        /// Nil while it shows nothing.
        var takes: (() -> CGRect?)? { didSet { tellVoiceOver() } }
        private var drawn: CGSize?

        init(_ content: UIView) {
            super.init(frame: content.bounds)
            backgroundColor = .clear
            content.frame = bounds
            content.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(content)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func cover(_ window: UIWindow) {
            guard superview !== window else { return }
            autoresizingMask = [.flexibleWidth, .flexibleHeight]
            frame = window.bounds
            window.addSubview(self)
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            defer { drawn = bounds.size }
            if let drawn = drawn, drawn != bounds.size { onResize?() }
            tellVoiceOver()
        }

        /// Nothing shown, nothing read; the whole window covered, nothing behind it read.
        private func tellVoiceOver() {
            accessibilityElementsHidden = takes == nil
            accessibilityViewIsModal = takes?()?.contains(bounds) == true
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            takes?()?.contains(point) == true
        }
    }
}
#endif
