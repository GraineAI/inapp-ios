#if os(iOS)
import SwiftUI
import UIKit

/**
 * THE BIGGER CHAT WINDOWS the bar draws over the app — contract/DESIGN.md
 * "Chat window" → Size, where to put them decided by ChatWindowLayout:
 *
 *   sheet    up from the bottom of a phone, its top edge 8% of the screen
 *            below the top safe area, corners at the top only, the app dimmed
 *            behind it (a tap there closes it), a grab handle that closes it
 *            when dragged down or flung;
 *   panel    420 wide, min(760, 90% of the screen) tall, in an iPad's bottom
 *            corner 24 in from the safe area, the whole frame, no dimming;
 *   screen   all of it: the chat's own background to every edge, the header's
 *            fill behind the status bar.
 *
 * Drawn in the bar's own overlay rather than presented: a presented cover
 * takes the app's views out of the window (SwiftUI says they disappeared,
 * and the bar would hang up the chat it is showing), and the bar already
 * lives above the app at its root. Laid out from the key window's size and
 * safe areas, ignoring the safe area of whatever the app mounted the bar in.
 * A bar in a view of its own that the app places (Compose Multiplatform, an
 * Objective-C app) has it drawn on the window (GraineWindowLayer.swift).
 */
struct GraineBigChat<Content: View>: View {
    let presentation: ChatWindowLayout.Presentation
    let tokens: GraineThemeTokens
    /// The keyboard's height over the window's bottom edge; 0 while it is down.
    let keyboard: CGFloat
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var window: UIWindow? { GraineVoice.keyWindow() }
    private var screen: CGSize { window?.bounds.size ?? UIScreen.main.bounds.size }
    private var safe: UIEdgeInsets { window?.safeAreaInsets ?? .zero }
    /// The composer above the keyboard, else above the home indicator.
    private var bottomPad: CGFloat { keyboard > 0 ? keyboard : safe.bottom }

    var body: some View {
        // From the screen's corner, never centred in the room left to it: with the keyboard up SwiftUI takes its height
        // off that room, `keyboard` is already the chat's own account of it, and the header left the screen.
        // The guide knows each for the SDK's own: a touch there is never the person taking over from it.
        GeometryReader { _ in
            switch presentation {
            case .sheet: sheet.background(GraineGuideOwnRegion(chat: true))
            case .panel: panel
            default: fullScreen.background(GraineGuideOwnRegion(chat: true))
            }
        }
        .ignoresSafeArea()
    }

    // MARK: Sheet

    private var sheet: some View {
        let top = safe.top + CGFloat(ChatWindowLayout.sheetTop) * screen.height
        let radius = CGFloat(tokens.shape.radius.xl)
        return ZStack(alignment: .bottom) {
            Color.graineHex(tokens.colors.scrim).opacity(0.4)
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityLabel("Close the chat")
                .accessibilityAddTraits(.isButton)
            VStack(spacing: 0) {
                handle
                content()
                    .padding(.bottom, bottomPad)
            }
            .frame(width: screen.width, height: max(0, screen.height - top))
            .background(Color.graineHex(tokens.chatOrClassic.bottomFill))
            .clipShape(GraineTopRounded(radius: radius))
            .modifier(SheetShadow(tokens: tokens))
            .offset(y: pull)
            // Only a drag that starts on the handle or the header pulls the sheet; the thread scrolls.
            .simultaneousGesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .local)
                    .onChanged { value in
                        guard value.startLocation.y < CGFloat(Self.handleStrip + VoiceBar.Chat.header) else { return }
                        pull = max(0, value.translation.height)
                    }
                    .onEnded { value in
                        guard value.startLocation.y < CGFloat(Self.handleStrip + VoiceBar.Chat.header) else { return }
                        let flung = value.predictedEndTranslation.height - value.translation.height > 120
                        if value.translation.height > CGFloat(Self.closeDrag) || flung {
                            pull = 0
                            onClose()
                        } else {
                            withAnimation(tokens.motion.animation(reduceMotion: reduceMotion)) { pull = 0 }
                        }
                    }
            )
            // The sheet as a whole is modal: on a plain stack each element would be, and VoiceOver be left with the last.
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .frame(width: screen.width, height: screen.height)
    }

    /// The grab handle: a strip in the header's fill (a plain header's is the wallpaper's), a short bar in it.
    private var handle: some View {
        let windowed = tokens.chrome == .window
        let header = tokens.chatOrClassic.header
        let bar = windowed ? tokens.colors.textMuted : header.fill.textMuted
        return ZStack {
            if windowed {
                Color.graineHex(tokens.colors.surfaceRaised)
            } else {
                headerFill
            }
            Capsule()
                .fill(Color.graineHex(bar).opacity(0.5))
                .frame(width: CGFloat(Self.handleWidth), height: CGFloat(Self.handleHeight))
        }
        .frame(height: CGFloat(Self.handleStrip))
        .accessibilityHidden(true)
    }

    // MARK: Panel

    /// The panel's own size: shorter while the keyboard leaves it less room.
    private var panelSize: CGSize {
        let size = ChatWindowLayout.panelSize(height: Double(screen.height))
        let room = max(0, screen.height - safe.top - safe.bottom - 2 * CGFloat(ChatWindowLayout.panelInset) - keyboard)
        return CGSize(width: CGFloat(size.width), height: min(CGFloat(size.height), room))
    }

    private var panel: some View {
        let (size, inset) = (panelSize, CGFloat(ChatWindowLayout.panelInset))
        return content()
            .frame(width: size.width, height: size.height)
            // Only the panel: the app is in reach round it, for the person and for the guide.
            .background(GraineGuideOwnRegion(chat: true))
            .padding(.trailing, inset + safe.right)
            .padding(.bottom, inset + max(safe.bottom, keyboard))
            .frame(width: screen.width, height: screen.height, alignment: .bottomTrailing)
    }

    /// Where a touch is the chat's, in the window's points: everywhere but around a panel, which leaves the app in reach.
    func takes(rightToLeft: Bool) -> CGRect {
        guard presentation == .panel else { return .infinite }
        let (size, side) = (panelSize, CGFloat(ChatWindowLayout.panelInset) + safe.right)
        let bottom = screen.height - CGFloat(ChatWindowLayout.panelInset) - max(safe.bottom, keyboard)
        return CGRect(x: rightToLeft ? side : screen.width - side - size.width, y: bottom - size.height, width: size.width, height: size.height)
    }

    // MARK: Screen

    /// The header's fill, carried behind the status bar and into the grab handle — solid where a plain header's wallpaper would show through.
    private var headerFill: some View {
        let chat = tokens.chatOrClassic
        let frost = chat.header.style == "surface" ? (chat.glass?.surface ?? tokens.glass) : chat.glass?.surface
        return ZStack {
            if chat.header.style == "plain" { Color.graineHex(chat.header.fill.color) }
            GraineChatHeaderFill(header: chat.header, frost: frost, scheme: tokens.scheme)
        }
    }

    private var fullScreen: some View {
        let windowed = tokens.chrome == .window
        return VStack(spacing: 0) {
            // The header's fill behind the status bar.
            Group {
                if windowed { Color.graineHex(tokens.colors.surfaceRaised) } else { headerFill }
            }
            .frame(height: safe.top)
            content()
                .padding(.bottom, bottomPad)
                .padding(.leading, safe.left)
                .padding(.trailing, safe.right)
        }
        .frame(width: screen.width, height: screen.height)
        .background(Color.graineHex(tokens.chatOrClassic.bottomFill))
        // As a whole, like the sheet.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    static var handleStrip: Double { 16 }
    static var handleWidth: Double { 36 }
    static var handleHeight: Double { 5 }
    /// Dragged down this far (points), a sheet closes.
    static var closeDrag: Double { 80 }
}

/// The floating shadow, unless the design draws a hard offset — which has nowhere to show at the screen's edges.
private struct SheetShadow: ViewModifier {
    let tokens: GraineThemeTokens
    func body(content: Content) -> some View {
        if tokens.elevation.hardOffset == nil, let s = tokens.elevation.floating {
            content.shadow(color: Color.graineHex(s.color).opacity(s.opacity), radius: CGFloat(s.blur / 2), x: 0, y: CGFloat(s.y))
        } else {
            content
        }
    }
}

/// A rectangle with its top corners rounded: a sheet meets the bottom edge square.
struct GraineTopRounded: Shape {
    let radius: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(
            roundedRect: rect, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: radius, height: radius)
        ).cgPath)
    }
}
#endif
