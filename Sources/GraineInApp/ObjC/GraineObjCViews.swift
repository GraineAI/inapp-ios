#if os(iOS)
import SwiftUI
import UIKit

/*
 * THE SDK'S OWN SCREENS, AS VIEW CONTROLLERS — for an Objective-C app, and
 * for a bridge that hosts native views (Compose Multiplatform's
 * UIKitViewController in ai.graine:inapp-kmp-compose). Each draws in the
 * brand's design from the session, exactly as the SwiftUI views do.
 */
extension GraineObjC {
    /**
     * The chat as a screen. `onClose`: the header's close control (nil: no
     * close control — the navigation it sits in closes it). It connects when
     * it appears and hangs up when it goes.
     */
    @objc(chatViewControllerWithOnClose:)
    public func chatViewController(onClose: (() -> Void)?) -> UIViewController {
        host(GraineChatView(graine: graine, onClose: onClose))
    }

    /// The call screen for while the app is open: ringing, connecting, the call, ended, and a missed ring with Call back.
    @objc(callViewController)
    public func callViewController() -> UIViewController {
        host(GraineCallView(calls: graine.calls))
    }

    /**
     * The voice bar, filling the view it is given and drawn at its bottom.
     * `name`: the agent's name beside the status (nil: the dashboard's
     * heading). `onClose`: the user hung up, or closed the bar with no call.
     * It mounts the engine when it appears, if nothing has.
     */
    @objc(voiceBarViewControllerWithName:onClose:)
    public func voiceBarViewController(name: String?, onClose: (() -> Void)?) -> UIViewController {
        bar(name: name, onReach: nil, onClose: onClose)
    }

    /**
     * The same bar for a host that draws it only inside the room it gives, as
     * Compose Multiplatform does. `onReach` hears, on the main thread, the room
     * the bar takes, in points from the lower edge of its view: `height`, about
     * 90 alone and more with its chat or a component above it, and `lift`, how
     * far the keyboard has raised it. Give the view both together, its lower
     * edge where it is.
     */
    @objc(voiceBarViewControllerWithName:onReach:onClose:)
    public func voiceBarViewController(name: String?, onReach: @escaping (_ height: Double, _ lift: Double) -> Void, onClose: (() -> Void)?) -> UIViewController {
        bar(name: name, onReach: { onReach(Double($0), Double($1)) }, onClose: onClose)
    }

    private func bar(name: String?, onReach: ((CGFloat, CGFloat) -> Void)?, onClose: (() -> Void)?) -> UIViewController {
        host(GraineAgentBar(config: GraineAgentBarConfig(
            graine: graine, name: name, accent: nil, bottomInset: 8, draggable: false, initialOffset: 0, onPlacementChange: nil,
            autoAttach: true, surface: .voice, onClose: onClose, inPlace: true, onReach: onReach
        ), accessory: EmptyView()))
    }

    /**
     * The booking sheet, over whatever is on screen: a sheet on an iPhone, a
     * centred panel on an iPad. `reason` fills "What's it about?". The block
     * hears the booked call once the sheet closes — nil when nothing was
     * booked — on the main thread. Check `bookingAvailable` before offering it.
     */
    @objc(presentBookingWithReason:completion:)
    public func presentBooking(reason: String?, completion: @escaping (GraineObjCScheduledCall?) -> Void) {
        onMain { [graine] in
            graine.presentBooking(reason: reason) { call in completion(call.map { GraineObjCScheduledCall($0) }) }
        }
    }

    private func host<V: View>(_ view: V) -> UIViewController {
        let controller = GraineHostedScreen(rootView: view)
        controller.view.backgroundColor = .clear
        return controller
    }
}

/// A screen of ours in a view of the host's.
final class GraineHostedScreen<Content: View>: UIHostingController<Content> {
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        view.graineOpensItsWrapper()
    }
}

extension UIView {
    /**
     * Compose Multiplatform puts a screen of ours in a wrapper that calls itself one element to a screen reader, without
     * words, and everything inside is then out of VoiceOver's reach: the chat, the bar, the call. A wrapper that holds
     * nothing but our view, and says nothing of its own, isn't an element.
     */
    func graineOpensItsWrapper() {
        guard let wrapper = superview, wrapper.isAccessibilityElement, wrapper.subviews == [self], (wrapper.accessibilityLabel ?? "").isEmpty else { return }
        wrapper.isAccessibilityElement = false
    }
}
#endif
