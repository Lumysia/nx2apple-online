import XCTest
@testable import NXCore

final class StandardCloudFolderTests: XCTestCase {
    private let container = "/Users/a/Library/Mobile Documents/iCloud~io~github~lumysia~nx2apple-online/Documents"
    private let none = CloudSaveSync.Setting(source: .none, value: nil, folder: nil)

    override func setUp() { SaveLocations.standardCloudFolder = { [container] in container } }
    override func tearDown() { SaveLocations.standardCloudFolder = { nil } }

    func testAGameWithNothingSetSyncsThroughTheStandardFolder() {
        let cloud = SaveLocations.effectiveCloud(global: SaveGlobalSettings(), game: SaveGameOverride(), own: none)
        XCTAssertEqual(cloud, SaveLocations.EffectiveCloud(folder: container, source: .standard))
        let save = SaveLocations.EffectiveSave(path: URL(fileURLWithPath: "/tmp/save"), source: .standard, volumeHoldsSaves: true)
        XCTAssertEqual(SaveLocations.environment(save: save, cloud: cloud)["DM_SAVE_SYNC"], container, "the launcher hands the folder to the game")
    }

    func testEveryChoiceThePlayerMadeStillWins() {
        let own = CloudSaveSync.Setting(source: .preference, value: "/Users/a/Documents/Games/NX2Apple", folder: "/Users/a/Documents/Games/NX2Apple")
        XCTAssertEqual(SaveLocations.effectiveCloud(global: SaveGlobalSettings(), game: SaveGameOverride(), own: own).folder, own.value)
        XCTAssertNil(SaveLocations.effectiveCloud(global: SaveGlobalSettings(), game: SaveGameOverride(cloud: .off), own: none).folder)
        let mine = SaveGlobalSettings(cloudFolder: "icloud", cloudOn: true)
        XCTAssertEqual(SaveLocations.effectiveCloud(global: mine, game: SaveGameOverride(), own: none).folder, "icloud")
    }

    func testTurningCloudSavesOffForEveryGameStaysOff() {
        let off = SaveGlobalSettings(cloudFolder: container, cloudOn: false)
        XCTAssertNil(SaveLocations.effectiveCloud(global: off, game: SaveGameOverride(), own: none).folder)
        XCTAssertNil(SaveLocations.globalCloudFolder(off))
        XCTAssertEqual(SaveLocations.globalCloudFolder(SaveGlobalSettings()), container, "never set up: the card shows the standard folder as on")
    }

    func testNoStandardFolderLeavesAUsualStartUnchanged() {
        SaveLocations.standardCloudFolder = { nil }
        let cloud = SaveLocations.effectiveCloud(global: SaveGlobalSettings(), game: SaveGameOverride(), own: none)
        let save = SaveLocations.EffectiveSave(path: URL(fileURLWithPath: "/tmp/save"), source: .standard, volumeHoldsSaves: true)
        XCTAssertNil(SaveLocations.environment(save: save, cloud: cloud)["DM_SAVE_SYNC"])
    }
}
