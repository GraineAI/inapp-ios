#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import GraineInApp

/*
 * 0.16.4, A BIGGER CHAT WINDOW FOR VOICEOVER (UI/GraineChatSizes.swift): a sheet and a full screen are modal as a whole.
 * What is in them is read, the app behind is not. On a plain stack SwiftUI hands the mark to each element instead, and
 * only the last one — Send — could be reached. Runs on an iOS simulator, as GuideStageTests does.
 */
@MainActor
@Suite(.serialized) struct BigChatVoiceOverTests {
    /// What a screen reader walks: the elements with words, and which of the things on the way are marked modal.
    private func walk(_ o: NSObject, modal: inout [Bool], words: inout [String]) {
        guard !o.accessibilityElementsHidden else { return }
        if o.accessibilityViewIsModal { modal.append(o.isAccessibilityElement) }
        if o.isAccessibilityElement { words.append(o.accessibilityLabel ?? ""); return }
        var kids = o.accessibilityElements ?? []
        if kids.isEmpty { let n = o.accessibilityElementCount(); if n != NSNotFound, n > 0 { kids = (0..<n).compactMap { o.accessibilityElement(at: $0) } } }
        if kids.isEmpty { kids = (o as? UIView)?.subviews ?? [] }
        for case let kid as NSObject in kids { walk(kid, modal: &modal, words: &words) }
    }

    /// SwiftUI makes its accessibility tree only while something reads it: as a UI test does, this says that something is.
    private func somethingReads(_ on: Bool) {
        typealias Say = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW) else { print("AX no library"); return }
        for name in ["_AXSSetAutomationEnabled", "_AXSApplicationAccessibilitySetEnabled"] {
            guard let say = dlsym(library, name) else { print("AX no \(name)"); continue }
            unsafeBitCast(say, to: Say.self)(on ? 1 : 0)
        }
    }

    @Test(arguments: [ChatWindowLayout.Presentation.sheet, .screen])
    func oneModalThingWithEveryWordInIt(_ presentation: ChatWindowLayout.Presentation) async throws {
        somethingReads(true)
        defer { somethingReads(false) }
        let cases = try #require(try ContractFile.load("design.json")["cases"] as? [[String: Any]])
        let design = try #require(GraineDesign.parse(try #require(cases.first?["design"] as? [String: Any])))
        let chat = GraineBigChat(presentation: presentation, tokens: design.light, keyboard: 0, onClose: {}) {
            VStack { Text("Hi, I'm Ava."); Button("Send") {}; Button("Collapse") {} }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UIHostingController(rootView: chat)
        window.isHidden = false
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)

        var modal: [Bool] = [], words: [String] = []
        walk(window, modal: &modal, words: &words)
        #expect(modal == [false], "one group, and no element of its own: \(modal) \(words)")
        #expect(["Hi, I'm Ava.", "Send", "Collapse"].allSatisfy(words.contains), "\(words)")
        window.isHidden = true
    }
}
#endif
