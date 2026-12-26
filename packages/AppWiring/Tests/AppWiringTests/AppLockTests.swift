import Foundation
import LoomCore
import LoomSignalBridge
import LoomUI
import PlatformServices
import Strings
import SwiftSignalKit
import XCTest
@testable import AppWiring

private final class Key: LoomInputEvent {
    let eventKind = LoomEventKind.keyDown, keyCode: UInt16, eventModifiers: LoomModifierFlags, eventPhase: LoomEventPhase = [], eventWindow: LoomHostWindow? = nil, eventMomentum: LoomEventPhase = [], rawScrollDelta = (x: 0.0, y: 0.0, count: 0)
    let timestamp = 0.0, locationInWindow = CGPoint.zero, eventNumber = 0, clickCount = 0, deltaX: CGFloat = 0, deltaY: CGFloat = 0, scrollingDeltaX: CGFloat = 0, scrollingDeltaY: CGFloat = 0, hasPreciseScrollingDeltas = true
    let isDirectionInvertedFromDevice = true, magnification: CGFloat = 0, rotation: Float = 0, isARepeat = false, characters: String? = nil, charactersIgnoringModifiers: String? = nil

    init(_ key: KeyboardKey, _ modifiers: LoomModifierFlags = []) { (keyCode, eventModifiers) = (key.rawValue, modifiers) }
}

final class AppLockTests: WiringTestCase {
    func testNothingIsChangedBeforeTheLockIsKnownAndWhileItIsClosed() throws {
        let lock = try account().sharedContext.lock
        XCTAssertTrue(lock.refusesChanges)
        lock.start(AppLock.Host(windows: { [] }, hideContent: { _ in }, erase: { false }))
        waitUntil("Without a passcode the app is open") { !lock.refusesChanges }
        lock.update { $0.isScreenLocked = true }
        XCTAssertTrue(lock.refusesChanges)
        lock.update { $0.isScreenLocked = false; $0.isPasscodeLocked = true }
        XCTAssertTrue(lock.refusesChanges)
        lock.update { $0.isPasscodeLocked = false }
        XCTAssertFalse(lock.refusesChanges)
    }

    func testTheLockScreenTakesTheShortcutsOfTheWindowAndLeavesItsOwnKeys() {
        let page = NSObject(), lock = NSObject()
        var pressed: [String] = []
        func press(_ key: KeyboardKey, _ modifiers: LoomModifierFlags = []) { _ = window.router.key(Key(key, modifiers), isKeyWindow: { true }) }
        window.makeKeyAndOrderFront(nil)
        window.set(.Tab, .control, with: page, priority: .supreme) { _ in pressed.append("chats"); return .invoked }
        window.set(.Return, nil, with: page, priority: .modal) { _ in pressed.append("return"); return .invoked }
        AppLock.blockShortcuts(in: window, for: lock)
        press(.Tab, .control)
        press(.Return)
        XCTAssertEqual(pressed, ["return"])
        window.removeAllHandlers(for: lock)
        press(.Tab, .control)
        XCTAssertEqual(pressed, ["return", "chats"])
    }

    func testIdleTriggerRunsOnlyWithPasscodeTimeoutWhileUnlocked() {
        let timeout = ValuePromise<Int32?>(nil), locked = ValuePromise<Bool>(false), pipe = ValuePipe<Void>()
        var starts = 0, stops = 0, idle: TimeInterval = 10, results: [Bool] = []
        let signal = AppLock.idleTrigger(timeout: timeout.get(), isLocked: locked.get(), ticks: {
            starts += 1
            return pipe.signal() |> afterDisposed { stops += 1 }
        }, idleTime: { idle })
        let token = signal.start(next: { results.append($0) })
        defer { token.dispose() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        XCTAssertEqual(starts, 0)
        timeout.set(30)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        XCTAssertEqual(starts, 1)
        pipe.putNext(())
        idle = 35
        pipe.putNext(())
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        XCTAssertEqual(results, [false, true])
        locked.set(true)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        XCTAssertEqual(stops, 1)
        locked.set(false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        XCTAssertEqual(starts, 2)
        timeout.set(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        XCTAssertEqual(stops, 2)
    }

    func testRenderingVisibilityTracksHideUnhideAndOcclusion() {
        let center = NotificationCenter(), changed = Notification.Name("test.rendering.visibility")
        var visible = true, states: [Bool] = []
        do {
            let observer = RenderingVisibility(center: center, names: [changed], isRunning: true, isVisible: { visible }, apply: { states.append($0) })
            XCTAssertEqual(states, [true])
            visible = false
            center.post(name: changed, object: nil)
            visible = true
            center.post(name: changed, object: nil)
            XCTAssertEqual(states, [true, false, true])
            withExtendedLifetime(observer) {}
        }
        visible = false
        center.post(name: changed, object: nil)
        XCTAssertEqual(states, [true, false, true])
    }
}
