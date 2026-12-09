import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

extension Localizer {
    func online(_ notice: Notice) -> String {
        switch notice {
        case .unreachable: return t("online.error.unreachable")
        case .notAnInvite: return t("online.friends.error.notAnInvite")
        case .ownInvite: return t("online.friends.error.ownCode")
        case .codeNotFound: return t("online.friends.error.codeNotFound")
        case .notACode: return t("online.friends.error.notACode")
        case .alreadyFriends: return t("online.friends.error.alreadyFriends")
        case .noRoom: return t("online.error.noRoom")
        case .roomClosed: return t("online.error.roomClosed")
        case .needsPlayer: return t("online.error.needsPlayer")
        case .roomBack: return t("online.error.roomBack")
        default: return notice.reason ?? notice.kind
        }
    }

    func presence(_ presence: OnlinePresence) -> String {
        switch presence.status {
        case .offline: return t("online.friends.offline")
        case .online: return t("online.friends.online")
        case .playing:
            let game = OnlineLibrary.name(of: presence)
            return game.isEmpty ? t("online.friends.playingGame") : String(format: t("online.friends.playing"), game)
        }
    }
}
