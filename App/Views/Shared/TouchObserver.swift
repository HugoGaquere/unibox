import OSLog
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Tells a tap from a long press by the screen's own clock.
///
/// While the iPhone is busy, iOS may get to a long press only after the finger has left. A button then takes it for a tap,
/// and would open a chat, which tells its sender that you read it, instead of the menu with "Open in Incognito".
final class TouchObserver: UIGestureRecognizer {
    private static let log = Logger(subsystem: "io.github.hugogaquere.unibox", category: "touch")
    /// iOS opens menus after half a second.
    private static let longPress: TimeInterval = 0.6
    private static var latest: (duration: TimeInterval, noticedAt: TimeInterval)?
    private var beganAt: TimeInterval?

    /// For the action of a button that also has a menu.
    static func ifTapped(_ action: @escaping @MainActor () -> Void) {
        // The observer may hear of the end of the touch just after the button does.
        DispatchQueue.main.async {
            if let latest, isLate(latest, now: ProcessInfo.processInfo.systemUptime) {
                log.notice("A press of \(latest.duration, format: .fixed(precision: 1)) s came through as a tap")
            } else {
                action()
            }
        }
    }

    /// VoiceOver presses buttons without touching the screen, so an older touch says nothing.
    static func isLate(_ touch: (duration: TimeInterval, noticedAt: TimeInterval), now: TimeInterval) -> Bool {
        touch.duration >= longPress && now - touch.noticedAt < 0.3
    }

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    // It only looks on.
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard beganAt == nil, let touch = touches.first else { return }
        beganAt = touch.timestamp
        let delay = ProcessInfo.processInfo.systemUptime - touch.timestamp
        if delay > 0.3 { Self.log.notice("A touch was noticed \(delay, format: .fixed(precision: 1)) s late") }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let beganAt, let touch = touches.first {
            Self.latest = (touch.timestamp - beganAt, ProcessInfo.processInfo.systemUptime)
        }
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }

    override func reset() {
        super.reset()
        beganAt = nil
    }
}

/// Puts the observer on the window.
struct TouchObserving: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Anchor() }
    func updateUIView(_ view: UIView, context: Context) {}

    private final class Anchor: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, window.gestureRecognizers?.contains(where: { $0 is TouchObserver }) != true else { return }
            window.addGestureRecognizer(TouchObserver(target: nil, action: nil))
        }
    }
}
