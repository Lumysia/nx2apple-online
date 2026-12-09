import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

enum ChatFormat {
    static func when(_ date: Date, locale: Locale) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
            : date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))
    }

    static func kindKey(_ attachment: ChatAttachment) -> String {
        attachment.isImage ? "friends.chat.pictureMessage"
            : attachment.isVideo ? "friends.chat.videoMessage"
            : attachment.isAudio ? "friends.chat.audioMessage"
            : "friends.chat.fileMessage"
    }

    static func size(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }
}
