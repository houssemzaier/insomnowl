import XCTest
@testable import Core

final class LidWatchTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func at(_ total: TimeInterval, asleep: TimeInterval = 0) -> Clocks {
        Clocks(date: start + total, total: total, awake: total - asleep)
    }

    private func mac(closed: Bool, onCharger: Bool = true) -> Reading {
        var mac = Reading()
        mac.lidClosed = closed
        mac.onCharger = onCharger
        return mac
    }

    func testSaysItStayedAwake() {
        var lid = LidWatch()
        XCTAssertNil(lid.see(mac(closed: false), at: at(0)))
        XCTAssertNil(lid.see(mac(closed: true), at: at(10)))
        XCTAssertNil(lid.see(mac(closed: true), at: at(600)))
        XCTAssertEqual(lid.see(mac(closed: false), at: at(610)),
                       Closure(at: start + 10, seconds: 600, onBattery: false, secondsAsleep: 0))
        XCTAssertNil(lid.see(mac(closed: false), at: at(620)), "one answer per closed lid")
    }

    func testCountsTheTimeAsleep() {
        var lid = LidWatch()
        _ = lid.see(mac(closed: true, onCharger: false), at: at(0))
        XCTAssertEqual(lid.see(mac(closed: false, onCharger: false), at: at(1000, asleep: 940)),
                       Closure(at: start, seconds: 1000, onBattery: true, secondsAsleep: 940))
    }

    func testUnpluggedUnderTheClosedLidCountsAsBattery() {
        var lid = LidWatch()
        _ = lid.see(mac(closed: true), at: at(0))
        _ = lid.see(mac(closed: true, onCharger: false), at: at(10))
        _ = lid.see(mac(closed: true), at: at(20))
        XCTAssertEqual(lid.see(mac(closed: false), at: at(30))?.onBattery, true)
    }

    func testTheRealClocksAgreeWhileThisMacIsAwake() {
        let before = Clocks.now
        usleep(200_000)
        let after = Clocks.now
        XCTAssertEqual(after.total - before.total, after.awake - before.awake, accuracy: 0.05)
        XCTAssertGreaterThanOrEqual(after.total - before.total, 0.2)
    }
}
