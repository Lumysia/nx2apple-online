import XCTest
@testable import NXCore
@testable import NXModel
@testable import NXOnline
import OnlineKit

@MainActor final class OnlineNoticeTests: XCTestCase {
    func testEveryNoticeHasItsText() {
        let notices: [OnlineNotice] = [.unreachable, .notAnInvite, .ownInvite, .noRoom, .roomClosed, .needsPlayer, .roomBack]
        for lang in Lang.all {
            let loc = Localizer(lang)
            for notice in notices {
                let text = loc.online(notice)
                XCTAssertFalse(text.hasPrefix("online."), "\(lang.code) \(notice)")
                XCTAssertFalse(text.isEmpty || text.contains("%@"), "\(lang.code) \(notice)")
            }
            XCTAssertEqual(loc.online(.friends("no answer")), "no answer", lang.code)
        }
    }
}
