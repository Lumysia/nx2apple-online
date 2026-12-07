import Foundation
import XCTest

extension XCTestCase {
    /// Runs the main run loop until `condition` holds or `timeout` passes, and returns whether it held.
    /// Use it instead of a fixed `RunLoop.main.run(until:)` wait before checking the result of async work
    /// (a scan in a background task, a SwiftUI update): a fixed wait passes on a quiet Mac and fails on a busy CI runner.
    /// The assertion that follows still reports the failure; the return value is for callers that branch on it.
    @discardableResult
    func spinUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline { return false }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        return true
    }
}
