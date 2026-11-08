import AppKit

@MainActor
final class AnchoredWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}
