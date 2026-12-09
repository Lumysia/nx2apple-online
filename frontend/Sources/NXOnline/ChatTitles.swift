import NXCore
import NXLauncher
import NXModel
import BurrowModel

extension Localizer {
    /// A chat's name as BurrowModel gives it (`chatTitle(of:)`): never a bare "Someone".
    func chatTitle(_ title: ChatTitle) -> String {
        switch title {
        case .savedMessages: t("friends.saved.title")
        case .group(let name): name
        case .groupNotHere: t("friends.chat.groupGone")
        case .person(let name): name
        case .stranger(let code): String(format: t("friends.chat.stranger"), code)
        }
    }
}
