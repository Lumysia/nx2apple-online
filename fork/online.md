# How the online code works

What the online code (OnlineKit, the Mac's NXOnline, the iPhone shell's online screens) does that its names alone do not say. The code carries no comments ([AGENTS.md](../AGENTS.md)); this is where the reasons live, by file and declaration. Friends, chats, groups, own devices, profiles and relays are Burrow's `BurrowModel` (`P2PFriends` is its `Friends` with rooms added); their reasons are in Burrow's [docs/model.md](https://github.com/Lumysia/burrow/blob/main/docs/model.md).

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

## `online/Sources/OnlineKit/CloudSaveContainer.swift`

- **CloudSaveContainer**: The app's own iCloud container (`iCloud.io.github.lumysia.nx2apple-online`), where every game's cloud saves go until the player picks another folder. Upstream's cloud saves do the rest: `<container>/Documents/<TITLE ID>/<name>.dmsync`, Play waiting for the download, the conflict question and the backups. The Mac launcher reaches it as `~/Library/Mobile Documents/iCloud~io~github~lumysia~nx2apple-online/Documents`. It is SaveLocations' standard cloud folder (NXOnline `CloudSaveDefault`, set when the app starts), so the setup for every game, a game's own folder and a per-game override all still win, and turning cloud saves off for every game stays off. The iPhone app gets the container through its entitlement. `nx2a-install` builds the app with it when the signing profile carries one (`DM_ICLOUD_CONTAINER` for `build_shell.sh`), and the app asks iOS for its first container, so a build signed without one has no default.
- **CloudSaveFolder**: The iPhone app's default folder, resolved off the main thread when the app starts and again when the iCloud account changes (`NSUbiquityIdentityDidChange`). The library refreshes when it changes. Without iCloud on the device it is nil and nothing syncs, as before. On the Mac the folder is nil while iCloud Drive is off there.
- A device whose iCloud account is another person's syncs with that person's iCloud. The save names are already per player (`SaveSyncUsers`), so the account and the names agree.

## `online/Sources/OnlineKit/OnlineAvatar.swift`

- **AvatarAnimals**: NX2Apple Online's look for BurrowModel (`look`): the backgrounds and rings, made-up names, and the notes under `nx2a.`. The animals, their emoji and the default animal and colour of a player who chose none are Burrow's own (`Look.defaultAnimals`, `Look.animal(forKey:)`, `Look.color(forKey:)`), so every Burrow app draws a player the same way. The animal and colour live in Burrow's shared profile fields; `nx2a.animal` and `nx2a.color` are where they were before, and each device moves its own player's values over when it opens.
- **choseCatFace**: Lynx used to be drawn as 🐱, which is Cat's face now: a player who chose Lynx then chose that face, and is moved to Cat once (`OnlineProfiles`, which also sets it on the player friends see).
- **rings**: The ring colours of a player's devices (each device has its own, chosen at linking, changeable in the device list).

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

## `online/Sources/OnlineKit/OnlineLog.swift`

- **file**: Where the online notes (rooms, links, lobby) are also written, one timestamped line each. On iOS it is the app's `Documents/online-log.txt`, and the run before is kept as `online-log.prev.txt`, beside the game's `log.txt` and the shell's `shell-log.txt`, so a room's state can be read from the device afterwards. On the Mac the notes go only to the unified log (subsystem NX2Apple).

## `online/Sources/OnlineKit/OnlineNotice.swift`

- **Notice**: The room notices, next to BurrowModel's own.

## `online/Sources/OnlineKit/OnlinePlayer.swift`

- **OnlinePresence**: A game as it travels in Burrow's presence (title id, name and version from the player's library, its local communication ids, a hosted room), read from a person with `playing`. Burrow knows nothing of games: the game is the presence's activity, the app's own bytes (`PresenceGame.join`: the title id, then the name, version and ids), at most 1 KiB with the room.
- **playing**: Playing this game, with the name and version the player's library has for it.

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

- **shared**: This device's relays and boards, in `online-server.json` in the app's folder.

## `online/Sources/OnlineKit/OnlineTitles.swift`

- **OnlineTitles**: Games that are one game online: the two versions of a pair play in the same rooms (Scarlet with Violet), so a room for one is a room for the other.
- **isFor**: This room is for that game: the same title, or its pair.

## `online/Sources/OnlineKit/GameScreenshots.swift`

- **GameScreenshots**: The games' own screenshots on the Mac (front_mac.m saves them under ~/Pictures/nxnative/<title id>), newest first, for the chat's picture picker.

## `online/Sources/OnlineKit/P2PFriends.swift`

- **P2PFriends**: BurrowModel's `Friends` with what NX2Apple Online adds: rooms, public lobbies, the game a player plays, and the room's network bridge.
- **awaitingPlayer**: A room link opened on a device that has no player yet. The apps show the player setup while it is set, and once the player exists the room is joined and its game started (OnlineLinks.join), so a room never starts a game without it.
- **prepare**: The first open follows the profile that plays (OnlineProfiles); the default profile keeps the app's folder.
- **refresh**: Another of the player's devices hosting a room says so in its presence (`ownRoomOffers`); every game seen in presence teaches OnlineTitles its local communication ids. Only the identity of the profile that plays speaks for it: the profile takes its player's name and picture (OnlineProfiles.adoptOnline).
- **share**: Shares what the player is doing, with the room it hosts for that game. The player's own devices always get `presence`; friends get `friends` when given (the visibility setting), else the same.
- **watchApp**: Quitting the app is leaving the room on purpose (a crash or a forced end keeps it for a while instead). On iPhone and iPad a short switch to another app keeps the room: iOS gives the app some background time while a room is open (`holdRoomInBackground`); when it runs out iOS suspends the app, an unexpected end, so the room is kept for ten minutes, for a host and for a member.
- **notesToMove**: Nicknames and favourites this device kept for itself before they were notes become notes once (`moveMarksToNotes`): only for friends, and never over a note another device already set.

## `online/Sources/OnlineKit/P2PLobby.swift`

- **LobbyPayload**: What a host puts in its listing: who hosts, the game, a short note. Burrow carries up to 1 KiB, but only a payload of about 750 bytes or less is also listed on the DHT, the way rooms are found where Nostr relays are blocked (mainland China).
- **P2PFriends**: Public lobbies: rooms anyone playing the same game (same version, same local play bridge) can find and join, on top of Burrow's public listings. A lobby is watched while it is on screen.
- **lobbyTopic**: The lobby's topic: players only meet others who run the same game version over the same bridge.
- **watchLobby**: The patience timer starts with the search, so a search whose watch never starts (the online player stuck opening) still ends in "nothing yet" with Refresh, never an endless spinner. Each step goes to the log (`lobby:`), and Burrow's log says which proxy it uses and each Nostr relay it could not reach.
- **sortedLobby**: Rooms with places first, then the most players (a game is about to start), then the newest.

## `online/Sources/OnlineKit/PlayPanel.swift`

- **PlayPanelPart**: The order of the Play panel on the Mac and iOS, outside a room: the two ways to start (Open a room, with Play offline beside it), then Friends' rooms and Public rooms, then joining by a pasted link.

## `online/Sources/OnlineKit/P2PRooms.swift`

- **isPublic**: Listed in the game's public lobby (anyone may join, there is no code or link to share).
- **lines**: The room's text chat in the host's order, the last lines before joining first. Gone with the room.
- **RoomLink**: A member's link to the room's host (a room is a star through the host): round trip and path, as the QUIC connection measures it on its selected path.
- **relay**: The relay's host name when relayed (n0's carry the region: "use1-1.relay.n0.iroh.link").
- **region**: The relay's region code from its host name ("use1"), nil when direct or unknown.
- **regionLabel**: A short place name for the relay region ("EU"), the code itself when it is not one of n0's.
- **id**: One row per slot: one person can be in a room from two devices.
- **device**: The member's device (its endpoint id from the room's roster).
- **ownDevice**: The player's own device a member is on, from the player's device list: its name, ring colour and whether it is this one. Room panels on the Mac and iOS read a member's device here, so two rows of one player show which device each is. Nil for friends.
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

## `online/Sources/OnlineKit/RoomInvite.swift`

- **update**: A friend whose app speaks another Burrow wire version (`Person.compat`, from the handshake) shows who needs the update on the card, the room list and the friend row, never a Join that cannot work; a refused join says the same (`Notice.theyNeedUpdate` / `.weNeedUpdate`).
- **RoomInvite**: A room invite in a chat is one message whose text is the room link plus the game (as presence carries it), the host and how many are in. Its sender keeps it current by editing it (Burrow edits reach everyone, also people who are away): the player count as people come and go, ended when the room ends. Presence cannot say this, since it hides the room whenever the host shows friends less than their game. A pasted invite still opens the room (`OnlineRoom.read` ignores the query).
- **state**: In the room, open, or ended. An invite from before carries no host: it is open only while a friend or another own device still offers its room.
- **sendInvite**: Remembers the message (`p2p.invites`) so the edits can find it, also after a restart while the room is kept.
- **endInvites**: The room ended (closed by its host, ended for everyone, or not back in time): every invite to it says so. A guest who leaves stops following its invites without ending them (`forgetInvites`).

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
- **testEveryBurrowAppDrawsTheSameAvatar**: The picker offers Burrow's animals, a player who chose none gets Burrow's default, an animal another app offers is drawn as itself, and the animal and colour chosen under the old `nx2a.` fields carry over.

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

## `online/Sources/OnlineKit/RunningGames.swift`

- **RunningGames**: The games running on this device as the app knows them (Mac: game apps by their `DMTitleID`; iPhone: the shell's running game), and how to quit one the way the player would.
- **gameInRoom**: The open room's game while it runs: leaving or closing the room then asks first, never quitting it silently.
- **leaveRoom(_:)**: `.quit` ends the game the way its own quit does; `.keepPlayingOffline` sends the engine VLAN kind 4 (`offline`) so it plays on as a console without a network, then the room ends.
