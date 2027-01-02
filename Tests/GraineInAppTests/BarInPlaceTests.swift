#if os(iOS)
import Foundation
import SwiftUI
import Testing
import UIKit
@_spi(Preview) @testable import GraineInApp

/*
 * THE VOICE BAR IN A VIEW THE APP PLACES (ObjC/GraineObjCViews.swift), as Compose Multiplatform and an Objective-C app
 * have it: it says how much room it takes, and a bigger chat window is drawn on the window, not in the bar's strip.
 * Runs on an iOS simulator (UIKit, SwiftUI): xcodebuild test -scheme GraineInApp -destination 'platform=iOS Simulator,…'
 * -only-testing:GraineInAppTests/BarInPlaceTests
 */
@MainActor
@Suite(.serialized) struct BarInPlaceTests {
    /// A window with the bar in a strip at its bottom that cuts what is drawn outside it, as Compose does.
    @MainActor private final class Strip {
        let graine: GraineInApp
        private let preview: GraineChatPreview
        let window = UIWindow(frame: UIScreen.main.bounds)
        let strip = UIView()
        private(set) var heard: [(height: Double, lift: Double)] = []

        /// `plain`: the bar as a SwiftUI app lays it, over its root and in no view of its own.
        init(plain: Bool = false) throws {
            preview = GraineChatPreview(session: ["design": try BarInPlaceTests.design(), "appearance": ["mode": "both", "heading": "Tara"]])
            graine = preview.graine
            guard !plain else {
                window.rootViewController = UIHostingController(rootView: Color.clear.overlay(GraineAgentBar(graine: graine, name: "Tara")))
                window.isHidden = false
                return
            }
            let root = UIViewController()
            window.rootViewController = root
            window.isHidden = false
            root.view.frame = window.bounds
            strip.frame = CGRect(x: 0, y: window.bounds.height - 180, width: window.bounds.width, height: 180)
            strip.clipsToBounds = true
            root.view.addSubview(strip)
            let bar = GraineObjC(graine: graine).voiceBarViewController(name: "Tara", onReach: { [weak self] in self?.heard.append(($0, $1)) }, onClose: nil)
            root.addChild(bar)
            bar.view.frame = strip.bounds
            strip.addSubview(bar.view)
            bar.didMove(toParent: root)
        }

        /// The layer a bigger chat window is drawn on; nil before there has been one, and once the bar is gone.
        var layer: GraineWindowLayer.Room? { window.subviews.compactMap { $0 as? GraineWindowLayer.Room }.first }

        /// Where the chat's text field is, in the window.
        var field: CGRect? {
            func find(_ view: UIView) -> UITextField? {
                (view as? UITextField) ?? view.subviews.lazy.compactMap { find($0) }.first
            }
            return find(window).map { $0.convert($0.bounds, to: window) }
        }

        /// What the system says when the keyboard comes up.
        func keyboardUp(_ height: CGFloat) {
            let end = CGRect(x: 0, y: window.bounds.height - height, width: window.bounds.width, height: height)
            let about: [String: Any] = [
                UIResponder.keyboardFrameBeginUserInfoKey: NSValue(cgRect: end.offsetBy(dx: 0, dy: height)),
                UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: end),
                UIResponder.keyboardAnimationDurationUserInfoKey: 0.05,
                UIResponder.keyboardAnimationCurveUserInfoKey: 7,
                UIResponder.keyboardIsLocalUserInfoKey: true,
            ]
            for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidChangeFrameNotification] {
                NotificationCenter.default.post(name: name, object: UIScreen.main, userInfo: about)
            }
        }

        func barGoes() {
            for child in window.rootViewController?.children ?? [] {
                child.willMove(toParent: nil)
                child.view.removeFromSuperview()
                child.removeFromParent()
            }
        }
    }

    private static func design() throws -> [String: Any] {
        let cases = try #require(try ContractFile.load("design.json")["cases"] as? [[String: Any]])
        return try #require(cases.first?["design"] as? [String: Any])
    }

    /// Up to three seconds for what is awaited: a loaded Mac's simulator draws late.
    private func until(_ done: () -> Bool) async -> Bool {
        for _ in 0..<60 {
            if done() { return true }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return done()
    }

    private let middle = CGPoint(x: 195, y: 300)

    @Test func itSaysHowMuchRoomItTakes() async throws {
        let app = try Strip()
        defer { app.barGoes() }
        #expect(await until { !app.heard.isEmpty })
        let alone = app.heard.last?.height ?? 0
        #expect((80...100).contains(alone), "the bar alone, \(app.heard)")
        app.graine.chat.open()
        #expect(await until { (app.heard.last?.height ?? 0) > 200 }, "with its chat above it, \(app.heard)")
        #expect(app.layer == nil)
        app.graine.chat.guideStepAside()
        #expect(await until { app.heard.last?.height == alone }, "the chat folded away, \(app.heard)")
        #expect(app.heard.allSatisfy { $0.lift == 0 })
    }

    @Test func aBiggerChatIsOnTheWindowAndNotInTheStrip() async throws {
        let app = try Strip()
        #expect(await until { !app.heard.isEmpty })
        #expect(app.layer == nil, "nothing on the app's window before there is something to show")
        app.graine.chat.open(size: .large)
        #expect(await until { app.layer?.point(inside: middle, with: nil) == true })
        let layer = try #require(app.layer)
        #expect(layer.frame == app.window.bounds && app.window.subviews.last === layer)
        #expect(app.heard.allSatisfy { $0.height < 100 }, "the strip holds the bar alone, \(app.heard)")
        #expect(app.window.hitTest(middle, with: nil)?.isDescendant(of: layer) == true)

        app.graine.chat.guideStepAside()
        #expect(await until { !layer.point(inside: middle, with: nil) })
        #expect(app.window.hitTest(middle, with: nil)?.isDescendant(of: layer) != true, "the app hears its touches again")
        app.graine.chat.guideBringBack()
        #expect(await until { layer.point(inside: middle, with: nil) })

        app.barGoes()
        #expect(app.layer == nil, "gone with the bar")
    }

    /// The chat's own lift: its field right above the keyboard, in a SwiftUI app and in a view the app places. SwiftUI's
    /// lift on top of it (up to 0.16.3 the head left the screen by half the keyboard) comes only with a real keyboard:
    /// this test cannot see it. An app on a simulator does: open a large or full chat and tap its field.
    @Test(arguments: [true, false], [GraineChatSize.large, .full])
    func aBiggerChatsFieldStandsOnTheKeyboard(plain: Bool, size: GraineChatSize) async throws {
        let app = try Strip(plain: plain)
        defer { app.barGoes() }
        try? await Task.sleep(nanoseconds: 300_000_000)
        app.graine.chat.open(size: size)
        let bottom = app.window.bounds.height
        #expect(await until { (app.field?.maxY ?? 0) > bottom - 80 }, "at the window's foot, \(String(describing: app.field))")
        app.keyboardUp(300)
        #expect(await until { (app.field?.maxY ?? bottom) <= bottom - 300 })
        try? await Task.sleep(nanoseconds: 500_000_000)
        let field = try #require(app.field)
        #expect(field.maxY <= bottom - 300 && field.maxY > bottom - 380, "right above the keyboard, \(field)")
    }

    @Test func besideAPanelTheAppIsInReach() throws {
        let tokens = try #require(GraineDesign.parse(try Self.design())?.tokens(deviceDark: false))
        func takes(_ shown: ChatWindowLayout.Presentation, rightToLeft: Bool = false) -> CGRect {
            GraineBigChat(presentation: shown, tokens: tokens, keyboard: 0, onClose: {}) { EmptyView() }.takes(rightToLeft: rightToLeft)
        }
        let screen = GraineVoice.keyWindow()?.bounds.size ?? UIScreen.main.bounds.size
        let panel = takes(.panel)
        #expect(panel.width == 420 && panel.maxX <= screen.width - 24 && panel.maxY <= screen.height - 24)
        #expect(!panel.contains(CGPoint(x: panel.midX, y: 4)))
        #expect(takes(.panel, rightToLeft: true).minX >= 24)
        #expect(takes(.sheet).contains(CGPoint(x: 4, y: 4)) && takes(.screen).contains(CGPoint(x: 4, y: 4)))
    }

    /// What the Kotlin Multiplatform library asks for by name before it uses it.
    @Test func theFacadeAnswersByName() {
        for name in ["voiceBarViewControllerWithName:onClose:", "voiceBarViewControllerWithName:onReach:onClose:"] {
            #expect(GraineObjC.instancesRespond(to: NSSelectorFromString(name)), "-[GraineObjC \(name)]")
        }
    }
}
#endif
