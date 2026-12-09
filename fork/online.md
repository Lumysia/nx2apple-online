# How the online code works

What the online code (OnlineKit, the Mac's NXOnline, the iPhone shell's online screens) does that its names alone do not say. The code carries no comments ([AGENTS.md](../AGENTS.md)); this is where the reasons live, by file and declaration.

## `frontend-ios/Sources/ShellUI/OnlinePlayerSetup.swift`

- **AddDeviceSheet**: "Add a device": what to do on the other device, its code and (secondary) the keeper choice; then the link's words, the wait for the other side, and that it worked.

## `frontend-ios/Sources/ShellUI/OnlineSections.swift`

- **RoomLinkLabel**: A member's link to the host: round trip, direct or through a relay (and where), with a quality dot.

## `frontend-ios/Sources/ShellUI/ProfileSwitch.swift`

- **profiles.renamePlayer = { [weak settings] id, name in**: One name and one picture per profile: an online profile's are its online player's (OnlineProfiles.adoptOnline).

## `frontend/Sources/NXOnline/CopyButton.swift`

- **CopyFeedback**: Every copy button: after a copy it says so with a check for two seconds, then reads as before. The copy itself may come from the button or from elsewhere (a controller's activate): `CopyFeedback.flash` is what shows it.

## `frontend/Sources/NXOnline/FriendViews.swift`

- **StatusDot**: The status dot on every avatar: drawn above the picture (a glass or clipped picture must not hide it), with a ring in the colour behind it so it reads on any avatar colour, centred on the circle's edge at half past four.
- **inset**: From the box's corner to the point of the circle at 45°: (1 - 1/√2) of the radius in, the dot centred there.

## `frontend/Sources/NXOnline/OnlineLinkHandler.swift`

- **playTogether**: Whether two title IDs play together (one game's editions, OnlineTitles), for the launcher, which sees OnlineKit only through NXOnline.
- **note**: A line in the links log (OnlineLinks.note): why a refresh link did or did not start a build.

## `frontend/Sources/NXOnline/PlayRequests.swift`

- **PlayRequests**: Asks the room sheet of a game to open, from anywhere a game is played (a library card, its context menu, a finished build). The sheet of that game opens when its Play button is on screen.

## `frontend/Sources/NXOnline/PlayTogether.swift`

- **linkLabel**: This member's link to the host: round trip, and whether it goes direct or through a relay (and where).
- **PlayTogetherStep**: What the room sheet shows, read from the one room model: a room joined or opened anywhere (Friends, a link, a menu) shows as the room here.
- **PanelSize**: The room sheet's height: the first layout takes the content's own height, so the popover opens at its final size and place; later changes of content animate.

## `frontend/Sources/NXOnline/PlayerSetup.swift`

- **AddDeviceSheet**: The sheet behind "Add a device": what to do on the other device, its code, and (secondary) whether it becomes the keeper. The link's words and the wait for the other side show here too, then that it worked.

## `frontend/Sources/NXOnline/ProfileSync.swift`

- **`self?.report(players.profiles)`**: the store's sink sees the list before it changes
- **profiles.renamePlayer = { [weak self, weak players] id, name**: One name and one picture per profile: an online profile's are its online player's (OnlineProfiles.adoptOnline).

## `frontend/Sources/NXOnline/RoomChat.swift`

- **RoomChatPreview**: The room's newest line as one short preview: "Name: text".
- **RoomChatButton**: The sheet's way into the room chat: newest line and unread count; opens the conversation on the Friends page.

## `frontend/Tests/NXOnlineTests/ProfileSyncTests.swift`

- **`defer { withExtendedLifetime(sync) {} }`**: the sync renames through weak references
- **testAnOnlineProfileTakesItsOnlinePlayersNameAndPicture**: One name and one picture per profile: the top-bar button (players' name, profile picture) and Friends (the online player) read the same record once the online player is known.

## `frontend/Tests/NXOnlineTests/TestDefaults.swift`

- **TestDefaults**: A `UserDefaults` suite for one test, kept out of `~/Library/Preferences`. A suite with a plain name is a plist in `~/Library/Preferences`, and it stays there: removing the domain and deleting the file does not help, because cfprefsd writes an empty plist back a moment later. Each test run left about 180 of them. A suite named by an absolute path is a plist at that path instead, so every suite here is a file in a folder of this test process in the temporary directory, and the folder is removed when the process exits. A test needs no clean-up of its own. The same file is in NXCoreTests, NXModelTests and NX2AppleTests, because test targets cannot share a file without a package target of its own. `TestDefaultsTests` checks that the copies match and that no test makes a suite another way.
- **make**: A new, empty suite. `label` starts its file name, to tell the suites apart.
- **suite**: A new, empty suite and its name, for a test that passes the name on (`removePersistentDomain(forName:)` takes it).
- **folder**: The folder of this process's suites, removed at exit.

## `online/Sources/OnlineKit/OnlineAvatar.swift`

- **`if case .animal(let name) = avatar { return AvatarAnimals.emoji(name) `**: unknown: nil, the initial shows
- **animalField**: The profile field (Burrow 0.33: the app keeps its own fields) with the player's animal, as the picker names it ("Otter").
- **init**: A picture when the profile has one, else the animal of its fields; nil when it has neither (a friend on Burrow 0.32 or older, or another app): the apps then draw their own fallback.
- **known**: Animals other Burrow apps may set that the picker does not offer: shown as themselves, never as another animal. (`all` stays as it is: a player without a chosen animal gets one from it by key, and that must not change.)
- **emoji**: The animal's emoji, matched without regard to case ("cat" from a command line is Cat). Nil for a name no list has: the apps then show the player's initial, never a different animal.
- **choseCatFace**: Lynx used to be drawn as 🐱, which is Cat's face now: a player who chose Lynx then chose that face, and is moved to Cat once (`OnlineProfiles`, which also sets it on the player friends see).
- **rings**: The ring colours of a player's devices (each device has its own, chosen at linking, changeable in the device list).
- **ring**: A ring for a new device: the first one no other device wears, else the least worn.
- **rings**: Rings for the devices that have none (linked before rings), oldest first, each the least worn so far. Every device works out the same plan from the same list, so the keeper can fill in all of them and any device its own.

## `online/Sources/OnlineKit/OnlineLaunch.swift`

- **@MainActor**: What a game starts with, the same on the Mac launcher and the iPhone shell: the room's environment when a room is open for this game (DM_NETWORK=vlan, the bridge's address and relay, the room server, the local play table), else only the playing profile. `.roomLost` when a room was wanted for this game but could not be opened again; the caller decides whether to play offline and then asks `offline`.
- **immediate**: True when `environment` can answer at once, without opening anything (no room wanted for this game, or the room already open). The Mac launcher starts such games synchronously.
- **profile**: The playing profile's part (OnlineProfiles), under the room's: in a room the player's name and picture stay the room's.
- **offline**: The environment without a room: the playing profile only, so a game that asks for online gets none.

## `online/Sources/OnlineKit/OnlineLibrary.swift`

- **OnlineGameInfo**: A game as the player's own library knows it: the name in the player's language (from the game's control data) and the version of the build that plays.
- **@MainActor**: The app's library, asked by title id. The app connects it once (the launcher on the Mac, the shell on the iPhone); presence sends a game's name and version from it, and a friend's game is shown by the name the player's library has.
- **owned**: The game in the player's library that plays in a room for this title: the title itself, else its pair.
- **name**: The name to show for a game someone plays: the player's own library first, else the name they sent. Never the raw id: empty when neither knows it.
- **PresenceGame**: How a game travels in Burrow's presence: its name, and its version after a unit separator when known.

## `online/Sources/OnlineKit/OnlineLinks.swift`

- **showFriends**: Posted when the app should show the Friends page (the player setup), e.g. for a room link on a device with no player yet.
- **refresh**: Refreshes a built game (title ID) the way the library's Refresh button does. A link that arrives before the launcher set this (the link started the app) waits in `pendingRefresh` and runs as soon as it is set.
- **note**: One line per link and per reason a link did nothing, in the unified log (subsystem NX2Apple, category links): `log show --last 10m --predicate 'subsystem == "NX2Apple" AND category == "links"'`.
- **refreshLinksKey**: `nx2a-online://refresh/<title ID>` works only on a Mac that opted in, as it starts a build: `defaults write io.github.lumysia.nx2apple-online allowRefreshLinks -bool true`.

## `online/Sources/OnlineKit/OnlineNotice.swift`

- **codeNotFound**: No player has the friend code that was looked up.
- **notACode**: What was typed cannot be a friend code (16 letters and digits).
- **alreadyFriends**: The friend code belongs to someone who already is a friend.

## `online/Sources/OnlineKit/OnlinePlayer.swift`

- **playing**: Playing this game, with the name and version the player's library has for it.
- **nickname**: The name this player gave the friend, shown instead of the friend's own (Burrow friends only).
- **lastSeen**: When one of the friend's devices was last connected to this one (now while connected); nil if never.
- **ownName**: The name the player goes by themselves.

## `online/Sources/OnlineKit/OnlinePresenceFeed.swift`

- **visibilitySetting**: What friends see is a setting of the player, kept by Burrow on all of their devices; `visibilityKey` is this device's copy for before Burrow is open.
- **interval**: How often a running game is shared again.
- **settingSynced**: Burrow opened or another device changed it: the player's choice from Burrow, or this device's, given to Burrow once.
- **room**: A room the player still hosts stays on offer to friends; otherwise online again (offline only if chosen).
- **send**: `presence` goes to the player's own devices, `friends` (the visibility setting's view, default the same) to friends.

## `online/Sources/OnlineKit/OnlineProfiles.swift`

- **@MainActor**: What NX2Apple Online keeps for each of the device's player profiles, beside the launcher's own profile list (the Mac's PlayerProfileStore, the iPhone's ShellPlayerProfile; a profile there has an id, a user slot 1...8 and a name): whether it plays online, with which online identity (a Burrow identity of its own: data folder and keychain service), its picture, and which profile plays now. Switching profile switches the online identity with it (P2PFriends.rebind). The default profile keeps the identity, folders and keychain items NX2Apple Online had before profiles, so nothing changes for a player who never adds one.
- **pendingName**: Edited while another profile played: the online player takes it when the profile next plays.
- **pendingCat**: Moved from Lynx to Cat before the player friends see was (`AvatarAnimals.choseCatFace`).
- **renamePlayer**: The app renames its own player record (the launcher's player list belongs to the app). Set by ProfileSync and ProfileSwitch.
- **update**: The launcher reports its profile list whenever it changes (and at start), so games and the save sync know who is who.
- **mode**: A profile plays online once it was made online or went online. The default profile starts local-only on a new install and keeps the online player an earlier version made: online play begins when the player creates or links one.
- **shownName**: What a profile's look derives from: its online player's person once known, the same key friends, rooms and the game's picture use (so the colour behind the animal is one colour everywhere), else the profile id.
- **goLocal**: Makes an online profile local-only on this device: this device leaves the profile's online player (the player and its other devices stay), and its saves stop syncing.
- **renamed**: The profile manager renamed a profile. An online profile's name is its online player's: it goes out to friends now when the profile plays, else when it next plays.
- **adoptOnline**: The current online profile's player as Burrow has it (each refresh): its name and picture are the profile's, the same record friends see. Edits made while the profile was not playing go out first instead.
- **saveSyncUsers**: DM_SAVE_SYNC_USERS for the device's profiles by slot: an online profile syncs under its player ("p_<hash>"; the default profile takes over its file from before profiles), a local-only one does not sync, an unknown slot keeps the old name.
- **gameEnvironment**: The environment a game starts with for the current profile: its slot as user 1's preselection is the launcher's (DM_USER); this adds the save sync names and, outside rooms too, the profile's name and picture as the user's.
- **launchEnvironment**: What a game started now adds for the profile that plays: the save sync names of every profile, and the profile's name and picture as the user's (DM_USER itself is the launcher's, from its own selected profile).
- **save**: Every profile saved from this version on is past the move from Lynx to Cat.

## `online/Sources/OnlineKit/OnlineRelays.swift`

- **OnlineRelays**: The relays (iroh, for connections that cannot go direct) and boards (Nostr, where records are posted) this device uses. One list per device, not per profile: what is reachable depends on the network the device is on. Nil means Burrow's defaults, so a device that never changed them follows Burrow's own list as it changes.
- **address**: The address as it will be saved, or nil when it is not one: relays are https URLs, boards wss URLs.
- **canRemove**: The last relay stays: without one, players behind strict networks (mainland China among them) cannot be reached. Boards may all go, since friends and rooms also work through the DHT.
- **read**: A list with an entry that is no https relay or wss board is ignored as a whole, and Burrow's defaults are used.

## `online/Sources/OnlineKit/OnlineTitles.swift`

- **OnlineTitles**: Games that are one game online: the two versions of a pair play in the same rooms (Scarlet with Violet), so a room for one is a room for the other.
- **isFor**: This room is for that game: the same title, or its pair.

## `online/Sources/OnlineKit/P2PChat.swift`

- **ChatAttachment**: A picture or file sent in a chat. Kept as plain values so the apps never hold Burrow's record; `file(for:)` fetches it.
- **retracted**: Deleted for everyone by its author: shown in place as deleted, with no text or files.
- **canChange**: What the player may do to it: only their own messages change for everyone, and not once deleted.
- **inOrder**: A conversation reads in sent order: a message another device fills in later still goes where it was sent.
- **timeScale**: Burrow stamps in milliseconds; a seconds stamp (older entries) reads as is.
- **ChatTransfer**: A received file on its way to this device. Burrow keeps what arrived, so a paused transfer goes on from there.
- **readers**: Who has read `message` (the player's own): the friend in a chat, members in a group.
- **P2PFriends**: Direct messages with friends, through Burrow's inbox: text and pictures (a game's screenshots), unread counts for the apps' badges. One open chat at a time is marked read as messages arrive.
- **chatPictureLimit**: Pictures bigger than this are not sent (Burrow carries them, but a chat is no file transfer).
- **openChat**: The chat on screen: its latest messages are read in and marked read, and new ones are marked read as they come.
- **@discardableResult**: Sends any files, of any size (up to 16 in one message), with an optional caption. Burrow reads each file where it is and works out its type from its first bytes; the other side fetches it as a stream to disk.
- **file**: The attachment as a local file when it is here; otherwise its download starts (or goes on) and this returns nil: `chatTransfers` shows how far it is. In a group, `person` is the message's author.
- **download**: Fetches a received attachment to disk as a stream, with progress. `person` is who sent it: in a group, the message's author. Interrupted (the sender went away, the app closed), it is kept as paused and goes on by itself when the sender is back or the app opens again.
- **away**: The sender is away (or the link dropped): paused, and it goes on when they are back.
- **cancelDownload**: Stops a download for good (what arrived is dropped by Burrow in time); the chip offers to fetch it again.
- **resumeDownloads**: Paused downloads from `person` go on (they are back), or all of them (the app opened).
- **chatWork**: Sending says what went wrong in `chatError` (shown in the chat), not in the Friends notice.
- **readReceipts**: Whether this device tells friends how far the player read, and shows how far they did (both or neither).
- **chatRead**: Someone read further: another of the player's devices (the unread counts move) or a friend or member (ticks).
- **deleteForEveryone**: Deletes one of the player's own messages for everyone (whoever already got it may have kept a copy).
- **clearConversation**: Empties the conversation on all of this player's devices; new messages still come in.
- **chatHistoryChanged**: Another of the player's devices filled in this conversation: its order is rewritten, so what is shown is read again.
- **chatDelivered**: A friend's or, since Burrow 0.26, a group's devices hold these of the player's messages (conversation id as `person`).
- **GameScreenshots**: The games' own screenshots on the Mac (front_mac.m saves them under ~/Pictures/nxnative/<title id>), newest first, for the chat's picture picker.

## `online/Sources/OnlineKit/P2PFriendCode.swift`

- **FoundPlayer**: A player found by their friend code: shown before the request goes out, so the player can see who it reaches.
- **animal**: The animal they chose (the "nx2a.animal" field, as the picker names it); nil when they show a picture or set none.
- **color**: The background behind their avatar: the one they chose, else the one derived from them.
- **findPlayer**: Looks a friend code up, as typed ("xxxx xxxx...", any case, with or without dashes). Nil, with `notice` saying why, when it cannot be a code (.notACode), nobody has it (.codeNotFound), it is the player's own (.ownInvite), they are already friends (.alreadyFriends), or nobody could be asked (.unreachable).
- **friendCode**: A typed friend code in its written form "XXXX-XXXX-XXXX-XXXX" (Crockford base32: I and L read as 1, O as 0), or nil when it cannot be one.
- **@discardableResult**: Sends a friend request to a player found by code.

## `online/Sources/OnlineKit/P2PFriends.swift`

- **`if presence != .offline { resumeDownloads(from: person) }`**: a paused file from them goes on
- **lastSeen**: When this device last saw it (unix seconds, 0 never); now while connected.
- **color**: The device's ring colour ("#RRGGBB"): around the player's picture in games played from it.
- **confirmed**: This side said the words match; the link finishes when the other side says so too.
- **justLinked**: A device was just linked (on this side): the apps say so until the player moves on.
- **awaitingPlayer**: A room link opened on a device that has no player yet. The apps show the player setup while it is set, and once the player exists the room is joined and its game started (OnlineLinks.join), so a room never starts a game without it.
- **holdRoomInBackground**: While a room is open, ask iOS for background time so the node and the relay keep running through a short app switch. When it runs out iOS suspends the app: an unexpected end, so the room is kept for ten minutes, for a host and for a member.
- **profileApplied = true**: The first open follows the profile that plays (OnlineProfiles); the default profile keeps the folder above.
- **NotificationCenter.default.addObserver(forName: NSApplicatio**: Quitting the app is leaving the room on purpose (a crash or a forced end keeps it for a while instead).
- **NotificationCenter.default.addObserver(forName: UIApplicatio**: A short switch to another app keeps the room: iOS gives the app some background time while a room is open.
- **linkThisDevice**: Links this device to a player made on another device; `name` is what this device is called in the player's list (the device's own default, numbered if taken, when empty).
- **adoptIdentity**: The profile that plays takes this player's name and picture (one record, OnlineProfiles.adoptOnline).
- **catchUp**: Back in front: Burrow redials friends and the player's devices and fetches what came meanwhile, so the lists are current at a glance.
- **setting**: The player's settings Burrow keeps and syncs to all of their devices (0.33, newest change wins; keys `nx2a.<name>`). Nil before Burrow is open or when never set.
- **localSettings**: Settings without Burrow, for samples and tests (nil: Burrow's).
- **settingsObservers**: Called when Burrow opens and whenever another of the player's devices changed a setting (`BurrowEvent.synced`).
- **nicknameNote**: Burrow notes on a friend (0.33: kept with the friend and synced to all of the player's devices, newest change wins).
- **nicknamesKey**: Where this device kept nicknames and favourites before they were notes; moved into notes once (`moveMarksToNotes`).
- **notesToMove**: The notes the old lists become: only for friends, and never over a note another device already set.
- **moveMarksToNotes**: Nicknames and favourites this device kept for itself before Burrow 0.33 become notes, so the player's other devices get them too. A note another device already has wins; the old lists go once moved.
- **share**: Shares what the player is doing. The player's own devices always get `presence` (rooms included, so another device can offer Join); friends get `friends` when given (the visibility setting), else the same.
- **rebind**: Closes this identity and opens another (a profile switch): its own data folder and keychain service. Nothing of the old identity stays on screen; the room, if any, is left.
- **speaksForCurrent**: Only the identity of the profile that plays speaks for it (a switch changes the profile before this identity closes).
- **ownRoomOffers = known.compactMap { device in**: Another of the player's devices hosting a room says so in its presence (Burrow 0.7 hands it to the person's own devices).
- **deviceLabel**: A device's own default name: the Mac's computer name; on iPhone and iPad the model ("iPhone"), since iOS gives an app the name the owner chose only with an entitlement.
- **seen**: When another device was last seen by this one: connected now (within the last minute), at a time, or never.
- **placeholderLabel**: The label a keeper gives a device it adds; the device names itself as soon as it runs (nameThisDevice).
- **ringThisDevice**: This device names itself in the player's list when it still has the keeper's placeholder (or none): the name chosen while linking, else its default, numbered if another device has it. Devices linked before rings get one (`AvatarAnimals.rings(filling:)`): the keeper fills in every device, any other its own.

## `online/Sources/OnlineKit/P2PGroups.swift`

- **ChatGroup**: A group chat. Its messages, unread count and files go through the same chat calls as a friend's, with `conversation` in place of the person.
- **role**: The player's own role; nil once they left or were removed.
- **FriendsDirectory**: What the Friends page lists: requests, friends online then offline, then groups. Every row opens its conversation.
- **init**: Playing before merely online; within each, the latest conversation first, then by name.
- **loadGroups**: Reads the groups again (at open, and when Burrow says one changed).
- **@discardableResult**: A new group of friends (`people` are their person ids), with the player as its admin.
- **deliver**: A message to a friend or to a group, by its conversation id.

## `online/Sources/OnlineKit/P2PLobby.swift`

- **LobbyPayload**: What a host puts in its listing: who hosts, the game, a short note. Burrow carries up to 1 KiB, but only a payload of about 750 bytes or less is also listed on the DHT, the way rooms are found where Nostr relays are blocked (mainland China).
- **P2PFriends**: Public lobbies: rooms anyone playing the same game (same version, same local play bridge) can find and join, on top of Burrow's public listings. A lobby is watched while it is on screen.
- **lobbyTopic**: The lobby's topic: players only meet others who run the same game version over the same bridge.
- **sortedLobby**: Rooms with places first, then the most players (a game is about to start), then the newest.

## `online/Sources/OnlineKit/P2PNetworkCheck.swift`

- **P2PFriends**: Burrow's view of the network (relays, boards, addresses, the path to each device) as plain text the player can read and copy to whoever helps them. Takes up to about eight seconds.

## `online/Sources/OnlineKit/P2PRelaySettings.swift`

- **addRelay**: Adds a relay or board after checking it answers (unless `anyway`), then uses it at once.

## `online/Sources/OnlineKit/P2PRooms.swift`

- **isPublic**: Listed in the game's public lobby (anyone may join, there is no code or link to share).
- **lines**: The room's text chat in the host's order, the last lines before joining first. Gone with the room.
- **RoomLink**: A member's link to the room's host (a room is a star through the host): round trip and path, as the QUIC connection measures it on its selected path.
- **relay**: The relay's host name when relayed (n0's carry the region: "use1-1.relay.n0.iroh.link").
- **region**: The relay's region code from its host name ("use1"), nil when direct or unknown.
- **regionLabel**: A short place name for the relay region ("EU"), the code itself when it is not one of n0's.
- **id**: One row per slot: one person can be in a room from two devices.
- **gameOnlineInRoom**: A game in this room is connected to the room's game server: leaving or closing the room now ends its online play with an error.
- **roomKeepFor**: How long a room outlives an app that ended without leaving it (a crash, iOS stopping the app).
- **leaveRoomForQuit**: The player quit the app on purpose: their part of the room ends now (a host closes it for everyone, a member leaves), and the next start has no room. Waits briefly so the others hear it before the process ends.
- **mine**: Two devices of one player in one room: each says which it is ("Livia (iPhone)"); friends never see a suffix otherwise.
- **publicEvents = Task { [weak self] in**: Its events come from the room itself; Burrow hands only the identity's own room to the app's events.
- **keep**: The room this device is in, host or member, and when it was last alive (every minute while open). If the app ends without leaving (a crash, iOS stopping it, a reinstall), the next start comes back to it within roomKeepFor.
- **measureLinks**: Every few seconds. The roster carries the host's measurement of each member's link, the same numbers on every device; until it arrives, this device's own measurement fills in (a host measures every guest, a guest its link to the host).
- **@discardableResult**: Says a line in the room's chat; it shows when the host sends it back, in the same order for everyone.
- **resumeRoom**: At each start, and when Burrow reopens a hosted room: a host takes back the room Burrow reopened, a member joins its kept room again and gets its old slot. A room kept over roomKeepFor ago, or one that does not take the device back, is forgotten. A member that does not come back is dropped by the host after Burrow's one-minute place (a `left` event), on every device.
- **seated**: The room as its member list says: this device's slot is `me`, members not in the list are gone, and the count is of those connected.
- **OpenRoomOffer**: A room someone the player knows has open for a game: a friend (from their presence) or another of the player's own devices.
- **roomOffers**: The rooms open for this game that the player can join with one tap, own devices first, not the room already joined.

## `online/Sources/OnlineKit/RoomChatFeed.swift`

- **chatConversation**: The conversation id of the room's chat in the friends list, pinned at the top while the player is in a room.
- **author**: The person behind a line (by slot), or the name the line carries when the member has left.
- **chatMessages**: The room's lines as chat messages, so the room reads like any other conversation.
- **@MainActor**: Which room lines the player has seen, for the unread count on the room chat (in the sheet, on Play and in the friends list). Kept for the session only: a room's chat lives as long as the room.

## `online/Sources/OnlineKit/RoomProfile.swift`

- **RoomProfile**: What the player looks like to a game in a room, as a console user's profile: the player's name as the user's nickname (DM_ROOM_NICK) and their picture, or their animal on its colour, as the user's 256x256 baseline JPEG profile image (DM_ROOM_PICTURE). Games show these to the others in local play (names in the lobby, icons next to them).
- **nickname**: The nickname a game accepts: at most 32 bytes of UTF-8, cut on a character boundary. With `device` (another of the player's devices is in the same room), " (<device>)" follows the name, and the name is what gets shortened.
- **environment**: Writes `<folder>/room-profile.jpg` and returns the environment for the engine; nil values are left out.
- **jpeg**: A 256x256 baseline JPEG: the picture filling the square, or the animal's emoji on its colour; with `ring`, the device's ring around it (a band of a tenth of the side, and the corners outside it), so a round crop and a square one both show which device plays.

## `online/Sources/OnlineKit/VlanBridge.swift`

- **protocolVersion**: The bridge's wire format between devices. Players only meet in a public lobby when theirs match (P2PFriends.lobbyTopic); raise it with any change the other side must understand.
- **networkAccountID**: The network service account id a game sees in a room, 64-bit FNV-1a, never 0. The player's first device (earliest added) uses the Burrow person id, the one friend lists carry. Each other device hashes `person:device`, so two devices of one player in the same room are two accounts to the game and to the room server, and each keeps its id between rooms.

## `online/Tests/OnlineKitTests/OnlineRoomTests.swift`

- **profiles.noteCurrentPerson("person-a")**: The default profile's player is known; the guest's is not yet; the kid plays on this device only.

## `online/Tests/OnlineKitTests/ProfileLookTests.swift`

- **testAnOnlineProfileLooksLikeItsPlayerEverywhere**: The top bar, the switcher and the editors draw a profile from OnlineProfiles; Friends, rooms and the game's picture draw the player from its person. One online profile is one colour and one animal in all of them.

## `online/Tests/OnlineKitTests/RingTests.swift`

- **`if let dir = ProcessInfo.processInfo.environment["RING_PREVIEW_DIR"] {`**: a 64 px preview to look at
- **testTheGamesPictureWearsTheDevicesRing**: The game's picture: the profile picture, and the device's ring around it (corners included), whatever the picture is.

## `online/Tests/OnlineKitTests/SyncTests.swift`

- **SyncTests**: What a player sets once and sees on all of their devices (Burrow 0.33 syncs it; the app reads and writes it there).

## `online/Tests/OnlineKitTests/TestDefaults.swift`

- **TestDefaults**: A `UserDefaults` suite for one test, kept out of `~/Library/Preferences`. A suite with a plain name is a plist in `~/Library/Preferences`, and it stays there: removing the domain and deleting the file does not help, because cfprefsd writes an empty plist back a moment later. Each test run left about 180 of them. A suite named by an absolute path is a plist at that path instead, so every suite here is a file in a folder of this test process in the temporary directory, and the folder is removed when the process exits. A test needs no clean-up of its own. The same file is in the frontend's test targets, because test targets cannot share a file without a package target of its own. `TestDefaultsTests` checks that no test here makes a suite another way.
- **make**: A new, empty suite. `label` starts its file name, to tell the suites apart.
- **suite**: A new, empty suite and its name, for a test that passes the name on (`removePersistentDomain(forName:)` takes it).
- **folder**: The folder of this process's suites, removed at exit.
