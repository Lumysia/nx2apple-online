import XCTest
@testable import NXCore
@testable import NXModel
@testable import NXOnline
import BurrowModel
import OnlineKit

@MainActor final class OnlineNoticeTests: XCTestCase {
    func testEveryNoticeHasItsText() {
        let notices: [Notice] = [.unreachable, .notAnInvite, .ownInvite, .noRoom, .roomClosed, .needsPlayer, .roomBack, .theyNeedUpdate, .weNeedUpdate]
        for lang in Lang.all {
            let loc = Localizer(lang)
            for notice in notices {
                let text = loc.online(notice)
                XCTAssertFalse(text.hasPrefix("online."), "\(lang.code) \(notice)")
                XCTAssertFalse(text.isEmpty || text.contains("%@"), "\(lang.code) \(notice)")
            }
            XCTAssertEqual(loc.online(.failed("no answer")), "no answer", lang.code)
        }
    }
}
