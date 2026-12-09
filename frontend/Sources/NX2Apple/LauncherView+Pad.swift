import SwiftUI
import NXCore
import NXModel
import NXLauncher

extension LauncherView {
    /// A pad hint shows the glyph of the controller connected (the same ConsoleGlyphs the console mode uses), so it names the button
    /// that really performs the action on a DualSense, an Xbox or a Nintendo-layout controller.
    func padHint(_ role: ConsoleGlyphs.Role, _ label: String) -> some View {
        HStack(spacing: 7) {
            ConsoleGlyphView(glyph: ConsoleGlyphs.current().glyph(for: role), size: 18).foregroundStyle(LauncherPalette.accent)
            Text(label).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
        }
    }

    /// A controller's button (LauncherGamepad): the first press shows the focus (on the selected game's card in the library),
    /// then the D-pad moves it (PadFocus), A activates, B closes a sheet or goes back to the library, X opens the selected
    /// game's launch options, L and R switch the pages.
    func padAction(_ action: LauncherGamepad.Action) {
        if NSApp.modalWindow != nil || NSApp.keyWindow is NSSavePanel { return }
        if action == .select {   // the controller's Select-type button opens console mode
            guard libraryInputAvailable else { return }
            if let enterConsole { consolePrompt = false; enterConsole() }
            return
        }
        if consolePrompt {
            switch action {
            case .b: consolePrompt = false
            case .a: padFocus.activate()
            case .left: padFocus.horizontal(-1)
            case .right: padFocus.horizontal(1)
            case .up: padFocus.move(dx: 0, dy: -1)
            case .down: padFocus.move(dx: 0, dy: 1)
            default: break
            }
            return
        }
        if profileHelpOpen {
            if action == .b || action == .a { profileHelpOpen = false }
            return
        }
        if launchError != nil || library.error != nil {
            if action == .b || action == .a { launchError = nil; library.error = nil }
            return
        }
        if dropdowns.request != nil || dropdowns.custom != nil {
            padFocus.show(default: nil)
            switch action {
            case .b: dropdowns.close()
            case .a: padFocus.activate()
            case .up: padFocus.move(dx: 0, dy: -1)
            case .down: padFocus.move(dx: 0, dy: 1)
            default: break
            }
            return
        }
        let sheetOpen = padFocus.scope != "main" || stores.seedCompression.phase != nil || devices.shellCopy != nil || devices.shellWaiting || selectingGames || batchRefreshOpen || missingImgGuideFor != nil || rebuildSheetGame != nil || controllerSheet || supportedGames != nil || activityLogOpen || skippedItemsOpen || optionsFor != nil || controlsOpen || savesFor != nil || cheatsFor != nil || amiiboFor != nil || freeSpaceFor != nil || stores.buildFiles.confirming != nil || deleting != nil || removing != nil || renaming != nil || artworkEditor != nil || cloudGate.isActive || mngMigration.isActive
        switch ManagePad.route(action, menuOpen: manageOpenFor != nil, sheetOpen: sheetOpen, hasGame: library.selected != nil && page == .library) {
        case .close: manageOpenFor = nil; return
        case .swallow: return
        case .open:
            guard let game = library.selected else { return }
            padFocus.show(default: nil)   // the ring shows: the menu's own focus follows once it is drawn
            manageOpenFor = game.id
            return
        case .pass: break
        }
        if action == .b, padFocus.cancel() { return }
        if action == .b, padFocus.scope != currentPadScope { return }
        if mngMigration.isActive && [.b, .x, .l, .r].contains(action) { if action == .b { mngMigration.cancel() }; return }
        if cloudGate.isActive && [.b, .x, .l, .r].contains(action) { if action == .b { cloudGate.cancel() }; return }
        if action == .b, controllerMappingOpen { controllerMappingOpen = false; return }
        if action == .b, controllerSheet { controllerSheet = false; return }
        if action == .b, artworkEditor != nil { closeArtwork(save: false); return }
        if action == .b, savesFor != nil { padFocus.focused = "saves.done"; padFocus.activate(); return }
        if action == .b, cheatsFor != nil { padFocus.focused = "cheats.done"; padFocus.activate(); return }
        if action == .b, amiiboFor != nil { padFocus.focused = "amiibo.done"; padFocus.activate(); return }
        // The Free space sheet: B closes it, the D-pad and A work in it, X, L and R do nothing behind it
        if freeSpaceFor != nil && [.b, .x, .l, .r].contains(action) { if action == .b { freeSpaceFor = nil }; return }
        if deleting != nil && [.b, .x, .l, .r].contains(action) { if action == .b { deleting = nil }; return }
        if supportedGames != nil && [.b, .x, .l, .r].contains(action) { if action == .b { supportedGames = nil }; return }
        if activityLogOpen && [.b, .x, .l, .r].contains(action) { if action == .b { activityLogOpen = false }; return }
        if stores.seedCompression.phase != nil && [.b, .x, .l, .r].contains(action) { if action == .b { handleSeedCompressionPadBack() }; return }
        if skippedItemsOpen && [.b, .x, .l, .r].contains(action) { if action == .b { skippedItemsOpen = false }; return }
        if renaming != nil && [.b, .x, .l, .r].contains(action) { if action == .b { renaming = nil }; return }
        if action == .b {
            if devices.shellCopy != nil { devices.answerCopy(.skip) } else if devices.shellWaiting { devices.cancelWait() } else if batchRefreshOpen { batchRefreshOpen = false } else if missingImgGuideFor != nil { missingImgGuideFor = nil } else if rebuildSheetGame != nil { rebuildSheetGame = nil } else if optionsFor != nil { optionsFor = nil } else if controlsOpen { controlsCancelRequest += 1 }
            else if searching { searching = false; search = "" } else if page == .library && allGamesOpen { closeAllGames() } else if page != .library { page = .library }
            return
        }
        if !padFocus.visible {
            padFocus.show(default: manageOpenFor != nil ? ManagePad.firstFocus(manageItems(for: library.selected))
                          : artworkEditor != nil ? artworkPadFocus : !sheetOpen && page == .library ? library.selectedID.map { "card." + $0.uuidString } : nil)
            if [.up, .down, .left, .right].contains(action) { return }   // the first press only shows where the focus is
        }
        switch action {
        case .up: padFocus.move(dx: 0, dy: -1)
        case .down: padFocus.move(dx: 0, dy: 1)
        case .left, .right:
            let step = action == .left ? -1 : 1
            if !sheetOpen, page == .library, let focused = padFocus.focused, focused.hasPrefix("card."),
               let uuid = UUID(uuidString: String(focused.dropFirst(5))),
               let game = filteredGames.first(where: { $0.id == uuid }) {
                _ = moveCollectionFocus(game, by: step)
            } else {
                padFocus.horizontal(step)
            }
        case .a: padFocus.activate()
        case .x:
            if !sheetOpen, page == .library,
               let game = library.selected, game.isReady { optionsFor = game.id }
        case .l, .r:
            guard !sheetOpen, let at = LauncherPage.allCases.firstIndex(of: page) else { return }
            let pages = LauncherPage.allCases
            page = pages[(at + (action == .l ? pages.count - 1 : 1)) % pages.count]
        case .y, .plus, .select:   // Y is the Manage menu: ManagePad.route opened it above
            return
        case .b:
            return
        }
    }

    /// The scope a controller acts in when no menu is open: the innermost sheet, else the window.
    var currentPadScope: String {
        dropdowns.custom != nil ? "engineDropdown" : stores.seedCompression.phase != nil ? "seedCompress" : (devices.shellCopy != nil || devices.shellWaiting) ? "shellCopy" : updates.showUpdateSheet ? "update" : updates.uninstallPlan != nil ? "uninstall" : mngMigration.isActive ? "mngmigration" : cloudGate.isActive ? "cloudsave" : selectingGames ? "batch" : controllerSheet ? "console.controllers" : controllerMappingOpen ? "controls" : batchRefreshOpen ? "batchRefresh" : missingImgGuideFor != nil ? "imgGuide" : rebuildSheetGame != nil ? "rebuildMode" : artworkEditor != nil ? "artwork" : savesFor != nil ? "saves" : cheatsFor != nil ? "cheats" : amiiboFor != nil ? "amiibo" : freeSpaceFor != nil ? "free" : stores.buildFiles.confirming != nil ? "buildfiles" : deleting != nil ? "delete" : removing != nil ? "remove" : skippedItemsOpen ? "skipped" : activityLogOpen ? "activity" : supportedGames != nil ? "supported" : renaming != nil ? "rename" : optionsFor != nil ? "launch" : controlsOpen ? "controls" : "main"
    }
}
