import CoreGraphics
import Foundation
import ImageIO

extension OnlineFriends {
    public static func sample() -> OnlineFriends {
        let kart = OnlinePresence(status: .playing, titleID: "0400C3F00006E000", game: "Mario Kart World", detail: "Knockout Tour",
                                  room: "nx2a-online://room/0400C3F00006E000/K7P4-QX2M-9TDA")
        func own(_ id: String, _ name: String, _ code: String, _ animal: String? = nil, presence: OnlinePresence = .offline,
                 favorite: Bool = false, seen hoursAgo: Double? = nil) -> OnlinePlayer {
            var player = OnlinePlayer(key: .p2p(id), username: name, friendCode: code, color: AvatarAnimals.color(forKey: id), presence: presence,
                                      favorite: favorite, avatar: animal.map(OnlineAvatar.animal))
            player.lastSeen = hoursAgo.map { Date().addingTimeInterval(-$0 * 3600) }
            return player
        }
        let me = own("sakura", "Sakura", "BWRS-N02S-C1XV-GMT4", "Otter", presence: OnlinePresence(status: .online))
        let list = FriendList(
            friends: [
                own("mio", "Mio", "BA7G-T6AS-H0PG-CEM5", "Fox", presence: kart, favorite: true),
                own("kaito", "Kaito", "NYJR-1G8M-SG4W-ZV4B", "Panda", presence: OnlinePresence(status: .online)),
                own("rin", "rin", "NYZ6-BW4M-XCAS-J83C", seen: 3),
                own("yuki", "Yuki", "ATXM-5TN3-JX90-RY0P", "Cat", seen: 52)
            ],
            requests: [own("haru", "Haru", "CGMP-ECER-1Z6E-PBEX", "Penguin")],
            sent: [own("noa", "Noa", "T1EW-9B1X-HN8M-XKDZ", "Owl")])
        let p2p = P2PFriends(showing: me, list: list,
                             devices: [OnlineDevice(device: "phone", label: "iPhone", added: 1_796_000_000, this: true, keeper: true, color: "#E8618C"),
                                       OnlineDevice(device: "mac", label: "MacBook Pro", added: 1_796_400_000, this: false, keeper: false,
                                                    color: "#4C8DF6")])
        p2p.showSampleChats()
        return OnlineFriends(showing: p2p, me: me, invite: "nx2a-online://friend/sakura", blocked: [own("spam", "spam", "E0BV-DX5D-PE3Y-6YPH")])
    }
}

extension P2PFriends {
    public static let sampleGroup = ChatGroup(id: "friday", conversation: "group-friday", name: "Friday karts", role: .admin, members: 4)

    func showSampleChats() {
        let now = Date()
        func say(_ seq: UInt64, _ author: String, _ minutesAgo: Double, _ text: String, _ attachments: [ChatAttachment] = [],
                 editedMinutesAgo: Double? = nil, deleted: Bool = false) -> ChatMessage {
            ChatMessage(id: "sample-\(author)-\(seq)", seq: seq, author: author, mine: author == "sakura",
                        sent: now.addingTimeInterval(-minutesAgo * 60), text: deleted ? "" : text, attachments: deleted ? [] : attachments,
                        edited: editedMinutesAgo.map { now.addingTimeInterval(-$0 * 60) }, retracted: deleted)
        }
        let picture = ChatAttachment(hash: [0x51, 0x01], size: 482_113, name: "livery.png", mime: "image/png")
        let notes = ChatAttachment(hash: [0x51, 0x02], size: 184_320, name: "race-notes.pdf", mime: "application/pdf")
        try? FileManager.default.createDirectory(at: chatFiles, withIntermediateDirectories: true)
        SamplePicture.write(to: localFile(for: picture))
        let mio = [
            say(1, "mio", 95, "Are you around tonight?"),
            say(2, "sakura", 90, "Yes, I will open a room at nine", editedMinutesAgo: 86),
            say(3, "mio", 40, "Look at my new livery", [picture]),
            say(4, "sakura", 35, "So good! Here are my notes for the cups", [notes]),
            say(5, "mio", 20, "", deleted: true),
            say(6, "mio", 4, "See you in the lobby"),
        ]
        let kaito = [say(1, "kaito", 8, "Can you send me the room link?")]
        let friday = [
            say(1, "kaito", 70, "Same time on Friday?"),
            say(2, "mio", 66, "I am in"),
            say(3, "sakura", 60, "Me too, I will open a room"),
            say(4, "mio", 12, "Bring the blue shell"),
            say(5, "kaito", 11, "Always"),
        ]
        let group = Self.sampleGroup
        chats = ["mio": mio, "kaito": kaito, group.conversation: friday]
        groups = [group]
        chatList = [
            ChatConversation(person: "mio", unread: 2, last: mio.last, muted: false),
            ChatConversation(person: "kaito", unread: 1, last: kaito.last, muted: false),
            ChatConversation(person: group.conversation, unread: 3, last: friday.last, muted: false),
            ChatConversation(person: "stranger", unread: 0, last: say(1, "stranger", 3000, "Thanks for the game"), muted: false),
        ]
    }

    public static let sampleMembers = [
        ChatGroupMember(person: "sakura", role: .admin, friend: false),
        ChatGroupMember(person: "mio", role: .inviter, friend: true),
        ChatGroupMember(person: "kaito", role: .member, friend: true),
        ChatGroupMember(person: "yuki", role: .reader, friend: true),
    ]
}

enum SamplePicture {
    static func write(to url: URL, width: Int = 640, height: Int = 400) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        guard let space, let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let colors = [CGColor(red: 0.97, green: 0.52, blue: 0.30, alpha: 1), CGColor(red: 0.30, green: 0.36, blue: 0.86, alpha: 1)] as CFArray
        if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
        }
        context.setFillColor(CGColor(gray: 1, alpha: 0.9))
        context.fillEllipse(in: CGRect(x: 120, y: 90, width: 120, height: 120))
        context.fillEllipse(in: CGRect(x: 400, y: 90, width: 120, height: 120))
        context.fillEllipse(in: CGRect(x: 180, y: 150, width: 280, height: 120))
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
}

extension P2PFriends {
    public static func sample(hosting: Bool?) -> P2PFriends {
        let friends = P2PFriends(showing: OnlinePlayer(key: .p2p("sakura"), username: "Sakura", name: "Sunny Otter",
                                                       color: AvatarAnimals.color(forKey: "sakura"), avatar: .animal("Otter")))
        if let hosting {
            let members = hosting
                ? [RoomMember(person: "kaito", name: "Kaito", host: false, connected: true, slot: 1), RoomMember(person: "haru", name: "Haru", host: false, connected: false, slot: 2)]
                : [RoomMember(person: "mio", name: "Mio", host: true, connected: true), RoomMember(person: "kaito", name: "Kaito", host: false, connected: true, slot: 1)]
            var room = OnlineRoom(titleID: "0400C3F00006E000", code: "K7P4-QX2M-9TDA", hosting: hosting, players: 2, members: members)
            room.me = RoomMember(person: "sakura", name: "Sakura", host: hosting, connected: true, slot: hosting ? 0 : 2)
            if hosting {
                room.members[0].link = RoomLink(rttMs: 24, direct: true, relay: nil)
                room.members[1].link = RoomLink(rttMs: 182, direct: false, relay: "euc1-1.relay.n0.iroh.link")
            } else {
                room.me?.link = RoomLink(rttMs: 74, direct: false, relay: "use1-1.relay.n0.iroh.link")
                room.members[1].link = RoomLink(rttMs: 31, direct: true, relay: nil)
            }
            room.lines = [RoomLine(id: 1, slot: 1, name: "Kaito", text: "ready when you are", sent: Date().addingTimeInterval(-90)),
                          RoomLine(id: 2, slot: hosting ? 0 : 2, name: "Sakura", text: "starting now", sent: Date().addingTimeInterval(-30))]
            friends.room = room
        }
        return friends
    }
}

extension P2PFriends {
    public static func sampleSetup() -> P2PFriends { P2PFriends(showing: nil, phase: .needsSetup) }

    public static func sampleLinking(words: Bool) -> P2PFriends {
        let friends = P2PFriends(showing: nil, phase: .needsSetup)
        friends.showSample(linking: Linking(code: "7KQ4-M2XD", link: "nx2a-online://link/7kq4m2xd/sample",
                                            words: words ? ["harbor", "violet", "pencil", "summit"] : []))
        return friends
    }

    public static func sampleDevices() -> P2PFriends {
        P2PFriends(showing: OnlinePlayer(key: .p2p("sakura"), username: "Sakura", name: "Sunny Otter", color: AvatarAnimals.color(forKey: "sakura"),
                                         avatar: .animal("Otter")),
                   devices: [OnlineDevice(device: "mac", label: "MacBook Pro", added: 1_796_000_000, this: true, keeper: true),
                             OnlineDevice(device: "phone", label: "iPhone", added: 1_796_400_000, this: false, keeper: false)],
                   recoveryPhrase: "maple orbit candle velvet ridge harbor lantern pocket meadow silver thistle anchor "
                       + "cobalt willow ember prairie quartz saddle tunnel violet whisper zephyr acorn breeze")
    }
}
