import XCTest
@testable import OnlineKit

@MainActor final class DeviceHeatTests: XCTestCase {
    func testPlayWarnsFromSeriousOn() {
        XCTAssertFalse(DeviceHeat.isHot(.nominal))
        XCTAssertFalse(DeviceHeat.isHot(.fair))
        XCTAssertTrue(DeviceHeat.isHot(.serious))
        XCTAssertTrue(DeviceHeat.isHot(.critical))
    }

    func testTheWarningFollowsTheDevice() {
        let box = ThermalBox(.fair)
        let heat = DeviceHeat(state: { box.state })
        XCTAssertFalse(heat.hot)
        box.state = .serious
        heat.refresh()
        XCTAssertTrue(heat.hot)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("heat: the device is thermally serious or worse") })
        box.state = .nominal
        heat.refresh()
        XCTAssertFalse(heat.hot)
    }
}

private final class ThermalBox: @unchecked Sendable {
    var state: ProcessInfo.ThermalState
    init(_ state: ProcessInfo.ThermalState) { self.state = state }
}
