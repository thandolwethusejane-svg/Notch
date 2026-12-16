import Foundation
import Combine

/// A simple countdown timer for the notch.
final class CountdownController: ObservableObject {
    @Published private(set) var remaining: Int = 0      // whole seconds left
    @Published private(set) var isRunning = false

    /// Called when the countdown reaches zero.
    var onFinish: (() -> Void)?

    private var endDate: Date?
    private var ticker: Timer?

    /// "4:32" style text
    var display: String {
        String(format: "%d:%02d", remaining / 60, remaining % 60)
    }

    func start(minutes: Int) {
        cancel()
        endDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        remaining = minutes * 60
        isRunning = true

        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common) // keeps ticking while a menu is open
        ticker = t
    }

    func cancel() {
        ticker?.invalidate()
        ticker = nil
        endDate = nil
        isRunning = false
        remaining = 0
    }

    private func tick() {
        guard let endDate = endDate else { return }
        let left = Int(ceil(endDate.timeIntervalSinceNow))
        if left <= 0 {
            cancel()
            onFinish?()
        } else if left != remaining {
            remaining = left
        }
    }
}
