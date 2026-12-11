# Online screens: design rules

Every online screen on the Mac and iOS follows this file. Check a UI change against it before it merges.

## Foundations

- **Mac.** Use upstream's design system: the tokens in [`frontend/design-tokens/tokens.json`](../frontend/design-tokens/tokens.json) (`DS.Color`, `DS.Font`, `DS.Space`, `DS.Radius`, `DS.Control`) and the components in the table under [Design tokens and components](../frontend/README.md#design-tokens-and-components). Don't style text or buttons by hand when a component exists.
- **iOS.** Use the system controls and the shell's online styles in `frontend-ios/Sources/ShellUI/OnlineStyle.swift` (`onlinePrimaryButton`, `onlineForm`, `onlineSheet`, `onlineRow`).
- **Apple's Human Interface Guidelines** (macOS 26 and iOS 26): [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons), [Layout](https://developer.apple.com/design/human-interface-guidelines/layout), [Typography](https://developer.apple.com/design/human-interface-guidelines/typography), [Color](https://developer.apple.com/design/human-interface-guidelines/color), [Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts), [Popovers](https://developer.apple.com/design/human-interface-guidelines/popovers), [Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets).

## Rules

1. **One primary action per screen.** Only that action gets the primary style: the cream accent (`LauncherActionButtonStyle` or `DSPrimaryButtonStyle` on the Mac, `onlinePrimaryButton()` on iOS). Every other action uses the secondary style.
2. **Order actions by how often they're used.** The ways to start come first (Open a room, with Play offline beside it). Browsing comes next (Friends' rooms, Public rooms). Manual entry comes last (pasting a link or code).
3. **Paired buttons are equal width and fill the row**, as wide as the primary button above them. Side by side when they fit, stacked when they don't (`ViewThatFits`). The label sets the width inside the button, not a frame outside it.
4. **Destructive actions are a filled red button with a confirmation when anything is lost**: `DSDestructiveButtonStyle` (`status.errorFill`) on the Mac, `.borderedProminent` tinted red on iOS. Never bare red text.
5. **A value row** is the label, the value, then one trailing action (a room code with Copy).
6. **Captions** are footnote secondary text under the control they explain.
7. **Own devices** show the device's name and its ring (`p2p.ownDevice(of:)`), never a second copy of the player's avatar.
8. **Mac and iOS show the same items in the same order, from one shared definition in OnlineKit.** Each platform draws them with its own controls. For example, `PlayPanelPart` orders the Play panel.
9. **Text fits** at the largest and smallest text sizes and in Chinese and German: it wraps or the layout stacks, it is never cut off.

## Screens

| Screen | Mac (`frontend/Sources/NXOnline/`) | iOS (`frontend-ios/Sources/ShellUI/`) |
|---|---|---|
| Play panel and room | `PlayTogether.swift`, `OpenRoomForm.swift`, `RoomsSheet.swift` | `OnlinePlay.swift`, `OnlineSections.swift`, `OnlineLobby.swift`, `OnlinePlayTogether.swift` |
| Room chat | `RoomChat.swift` | `OnlineRoomChat.swift` |
| Room invite and restart in room | `RoomInviteCard.swift`, `RestartInRoomPrompt.swift` | `OnlineRoomInvite.swift`, `OnlineRestartInRoom.swift` |
| Friends | `FriendsPage.swift`, `FriendViews.swift`, `AddFriendCards.swift`, `FriendProfilePage.swift` | `OnlineFriendsView.swift`, `OnlineFriendsList.swift`, `OnlineFriendRows.swift`, `OnlineAddFriend.swift`, `OnlineFriendProfile.swift` |
| Chats and groups | `ChatThread.swift`, `ChatAttachments.swift`, `GroupViews.swift` | `OnlineChat.swift`, `OnlineGroups.swift` |
| Player, profile and devices | `PlayerSetup.swift`, `MyProfilePage.swift`, `ProfileSheet.swift`, `AvatarChooser.swift`, `DeviceRow.swift`, `DeviceSyncSheet.swift` | `OnlinePlayerSetup.swift`, `OnlineMyProfile.swift`, `OnlineDeviceSync.swift` |
| Online settings | `OnlineSettingsPage.swift`, `EmailCard.swift`, `MailAccountRows.swift`, `RelaysCard.swift` | `OnlineSettingsView.swift`, `OnlineEmailSettings.swift`, `OnlineNetworkCheck.swift` |

## Process

Check every UI change against this file. Take one preview snapshot of each screen it changes, and look at it before merging. Don't add UI test suites: Livia tests by hand.
