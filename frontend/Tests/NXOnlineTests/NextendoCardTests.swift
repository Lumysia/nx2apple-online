import XCTest
@testable import NXCore
@testable import NXModel
@testable import NXOnline
import NextendoKit

@MainActor final class NextendoCardTests: XCTestCase {
    /// Every notice is a sentence of the language files in every language, with its value in it.
    func testEveryNoticeHasItsText() {
        let notices: [NextendoNotice] = [.noClientID, .signedOut, .cancelled, .listener, .expired, .scope, .network, .http("500 boom"),
                                         .refused("access_denied"), .notAllowed(.unverified), .notAllowed(.discordUnlinked),
                                         .notAllowed(.suspended), .notAllowed(.disabled), .notAllowed(.elsewhere), .notAllowed(.unknown)]
        for lang in [Lang.en, .zh, .de, .fr] {
            let loc = Localizer(lang)
            for notice in notices {
                let text = loc.nextendo(notice)
                XCTAssertFalse(text.hasPrefix("nextendo."), "\(lang.code) \(notice)")
            }
            XCTAssertTrue(loc.nextendo(.http("500 boom")).contains("500 boom"), lang.code)
        }
    }
}
