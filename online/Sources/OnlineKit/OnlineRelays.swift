import Foundation
import BurrowModel

extension Relays {
    public static let shared = Relays(file: AppFolders.data().appendingPathComponent("online-server.json"))
}
