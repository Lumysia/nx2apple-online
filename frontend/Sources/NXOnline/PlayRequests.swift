import Foundation

/// Asks the room sheet of a game to open, from anywhere a game is played (a library card, its context menu, a finished
/// build). The sheet of that game opens when its Play button is on screen.
@MainActor package final class PlayRequests: ObservableObject {
    package static let shared = PlayRequests()

    @Published package private(set) var titleID: String?

    package func ask(_ titleID: String) { self.titleID = titleID.uppercased() }

    func answered() { titleID = nil }
}
