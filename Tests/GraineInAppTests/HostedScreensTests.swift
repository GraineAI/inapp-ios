#if os(iOS)
import SwiftUI
import Testing
import UIKit
@_spi(Preview) @testable import GraineInApp

/*
 * 0.16.4, OUR SCREENS INSIDE COMPOSE MULTIPLATFORM (ObjC/GraineObjCViews.swift). Compose puts each in a wrapper that calls
 * itself one element to a screen reader, without words: nothing inside could be reached with VoiceOver. And it cuts the
 * app's own content away under our view, so the card with the agent's words, while the guide has the chat folded away, is
 * drawn on the window instead of in the bar's view. Runs on an iOS simulator, as BarInPlaceTests does.
 */
@MainActor
@Suite(.serialized) struct HostedScreensTests {
    private let window = UIWindow(frame: UIScreen.main.bounds)

    private func preview() throws -> GraineChatPreview {
        let cases = try #require(try ContractFile.load("design.json")["cases"] as? [[String: Any]])
        let design = try #require(cases.first?["design"] as? [String: Any])
        return GraineChatPreview(session: ["design": design, "appearance": ["mode": "both", "heading": "Tara"]])
    }

    /// A view of ours as Compose hosts it, at the foot of an app's screen.
    private func wrap(_ ours: UIView, label: String? = nil, beside: UIView? = nil) -> UIView {
        let root = window.rootViewController ?? UIViewController()
        window.rootViewController = root
        window.isHidden = false
        root.view.frame = window.bounds
        let wrapper = UIView(frame: CGRect(x: 0, y: window.bounds.height - 120, width: window.bounds.width, height: 120))
        wrapper.isAccessibilityElement = true
        wrapper.accessibilityLabel = label
        wrapper.clipsToBounds = true
        ours.frame = wrapper.bounds
        wrapper.addSubview(ours)
        if let beside = beside { wrapper.addSubview(beside) }
        root.view.addSubview(wrapper)
        wrapper.layoutIfNeeded()
        return wrapper
    }

    private func until(_ done: () -> Bool) async -> Bool {
        for _ in 0..<60 {
            if done() { return true }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return done()
    }

    @Test func aScreenReaderGetsIntoEachOfThem() throws {
        defer { window.isHidden = true }
        let graine = try preview().graine
        let ours = GraineObjC(graine: graine)
        let screens: [(String, UIViewController)] = [
            ("the voice bar", ours.voiceBarViewController(name: "Tara", onClose: nil)),
            ("the chat", ours.chatViewController(onClose: nil)),
            ("the call", ours.callViewController()),
            ("the face stage", ours.avatarStageViewController(name: "Tara", role: nil, calls: nil, onChat: nil, onClose: nil)),
        ]
        for (name, screen) in screens {
            #expect(!wrap(screen.view).isAccessibilityElement, "\(name)")
        }
        #expect(!wrap(ours.avatarView()).isAccessibilityElement, "the face alone")
    }

    @Test func aViewOfTheAppsKeepsWhatItSays() throws {
        defer { window.isHidden = true }
        let ours = GraineObjC(graine: try preview().graine)
        #expect(wrap(ours.voiceBarViewController(name: "Tara", onClose: nil).view, label: "Ask Tara").isAccessibilityElement, "it has words of its own")
        #expect(wrap(ours.voiceBarViewController(name: "Tara", onClose: nil).view, beside: UIView()).isAccessibilityElement, "it holds more than ours")
    }

    @Test func theWordsOfAFoldedChatStandOnTheWindowAboveTheBar() async throws {
        defer { window.isHidden = true }
        let preview = try preview(), chat = preview.graine.chat
        var reach: [Double] = []
        let bar = GraineObjC(graine: preview.graine).voiceBarViewController(name: "Tara", onReach: { height, _ in reach.append(height) }, onClose: nil)
        let wrapper = wrap(bar.view)
        #expect(await until { !reach.isEmpty })
        let alone = try #require(reach.last)
        chat.open()
        #expect(await until { chat.online })
        func said(_ words: String) async -> Bool { await until { chat.turns.last?.text == words } }
        preview.deliver(["type": "text", "data": "<beginning_of_stream>Hi, I'm Tara.<end_of_stream>"])
        #expect(await said("Hi, I'm Tara."))
        chat.send("How do I pay?")
        #expect(await said("How do I pay?"))
        preview.deliver(["type": "text", "data": "<beginning_of_stream>Tap the black button.<end_of_stream>"])
        #expect(await said("Tap the black button."))
        #expect(wrapper.window?.subviews.contains { $0 is GraineWindowLayer.Room } != true, "nothing on the window while the chat is open")

        chat.guideStepAside()
        func card() -> GraineWindowLayer.Room? { window.subviews.compactMap { $0 as? GraineWindowLayer.Room }.first }
        #expect(await until { card()?.takes?() != nil && reach.last == alone }, "the card shows, and the bar takes the room of the bar alone: \(reach)")
        let place = try #require(card()?.takes?())
        let top = window.bounds.height - CGFloat(alone)
        #expect(place.maxY <= top + 24 && place.maxY > top - 24 && place.height < 80, "above the bar, \(place) for a bar from \(top)")
        #expect(card()?.point(inside: CGPoint(x: place.midX, y: place.midY), with: nil) == true)
        #expect(card()?.point(inside: CGPoint(x: place.midX, y: place.minY - 40), with: nil) == false, "the app above it hears its touches")

        chat.guideBringBack()
        #expect(await until { card()?.takes == nil }, "gone with the chat back")
    }
}
#endif
