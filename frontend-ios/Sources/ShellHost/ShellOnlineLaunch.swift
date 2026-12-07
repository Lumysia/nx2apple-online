import NextendoKit

/// The online part of a game's environment on the iPhone, decided as on the Mac (OnlineLaunch): the room's when one is open
/// for the game, so it joins the room's virtual LAN, else Nextendo's for a game enabled there. A room that could not be opened
/// again starts the game offline; the Friends page says the room closed.
public enum ShellOnlineLaunch {
    @MainActor public static func environment(titleID: String) async -> [String: String] {
        switch await OnlineLaunch.environment(titleID: titleID) {
        case .ready(let environment): return environment
        case .roomLost: return await OnlineLaunch.offline(titleID: titleID)
        }
    }
}
