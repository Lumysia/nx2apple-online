import XCTest
@testable import OnlineKit

final class AvatarWordsTests: XCTestCase {
    func testMadeUpNamesAndAnimalNamesComeInThePlayersLanguage() {
        let saved = (AvatarAnimals.word, AvatarAnimals.namePattern)
        defer { AvatarAnimals.word = saved.0; AvatarAnimals.namePattern = saved.1 }
        XCTAssertEqual(AvatarAnimals.madeUpName(adjective: "Lucky", animal: "Otter").name, "Lucky Otter")
        AvatarAnimals.word = { ["Lucky": "幸运", "Otter": "水獭"][$0] ?? $0 }
        AvatarAnimals.namePattern = { "%1$@%2$@" }
        let made = AvatarAnimals.madeUpName(adjective: "Lucky", animal: "Otter")
        XCTAssertEqual(made.name, "幸运水獭")
        XCTAssertEqual(made.preset, "Otter", "the stored animal stays the English key")
        XCTAssertEqual(AvatarAnimals.displayName("Otter"), "水獭")
        AvatarAnimals.word = { ["Lucky": "Felice", "Otter": "Lontra"][$0] ?? $0 }
        AvatarAnimals.namePattern = { "%2$@ %1$@" }
        XCTAssertEqual(AvatarAnimals.madeUpName(adjective: "Lucky", animal: "Otter").name, "Lontra Felice")
    }
}
