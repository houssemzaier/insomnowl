import XCTest
@testable import Core

final class RulesTests: XCTestCase {
    /// On battery, lid closed, kept awake so far.
    private func bag(_ change: (inout Reading) -> Void = { _ in }) -> Reading {
        var mac = Reading()
        mac.onCharger = false
        mac.charge = 84
        mac.lidClosed = true
        mac.sleepDisabled = true
        change(&mac)
        return mac
    }

    private func reason(_ mac: Reading) -> Reason? {
        var rules = Rules()
        return rules.reasonToSleep(mac, uptime: 0)
    }

    func testStaysAwakeOnTheChargerLidOpenOrClosed() {
        var mac = Reading()
        XCTAssertNil(reason(mac))
        mac.lidClosed = true
        XCTAssertNil(reason(mac))
        mac.charge = 3
        XCTAssertNil(reason(mac), "a charging battery has no floor")
    }

    func testStaysAwakeOnBatteryLidClosed() {
        XCTAssertNil(reason(bag()))
    }

    func testSleepsAt30Percent() {
        XCTAssertNil(reason(bag { $0.charge = 31 }))
        XCTAssertEqual(reason(bag { $0.charge = 30 }), .battery(30))
        XCTAssertEqual(reason(bag { $0.charge = 0 }), .battery(0), "an unreadable battery reads 0")
    }

    func testSleepsAfterFiveMinutesWithoutANetwork() {
        var rules = Rules()
        XCTAssertNil(rules.reasonToSleep(bag(), uptime: 1000))
        let offline = bag { $0.online = false }
        XCTAssertNil(rules.reasonToSleep(offline, uptime: 1010))
        XCTAssertNil(rules.reasonToSleep(offline, uptime: 1299))
        XCTAssertEqual(rules.reasonToSleep(offline, uptime: 1300), .offline)
    }

    func testAShortNetworkCutStartsTheCountAgain() {
        var rules = Rules()
        let offline = bag { $0.online = false }
        XCTAssertNil(rules.reasonToSleep(offline, uptime: 0))
        XCTAssertNil(rules.reasonToSleep(offline, uptime: 290))
        XCTAssertNil(rules.reasonToSleep(bag(), uptime: 295))
        XCTAssertNil(rules.reasonToSleep(offline, uptime: 590))
        XCTAssertEqual(rules.reasonToSleep(offline, uptime: 595), .offline)
    }

    func testTheNetworkDoesNotMatterOnTheCharger() {
        var rules = Rules()
        var mac = bag { $0.online = false; $0.onCharger = true }
        XCTAssertNil(rules.reasonToSleep(mac, uptime: 0))
        XCTAssertNil(rules.reasonToSleep(mac, uptime: 5000))
        mac.onCharger = false
        XCTAssertNil(rules.reasonToSleep(mac, uptime: 5010), "the count starts when the charger goes")
        XCTAssertEqual(rules.reasonToSleep(mac, uptime: 5300), .offline)
    }

    func testSleepsWhenItHeatsUpSoonerOnBattery() {
        XCTAssertNil(reason(bag { $0.heat = 1 }))
        XCTAssertEqual(reason(bag { $0.heat = 2 }), .heat)
        XCTAssertNil(reason(bag { $0.heat = 2; $0.onCharger = true }))
        XCTAssertEqual(reason(bag { $0.heat = 3; $0.onCharger = true }), .heat)
    }

    func testOnceAsleepOnBatteryOnlyTheLidOrTheChargerWakesIt() {
        XCTAssertEqual(reason(bag { $0.sleepDisabled = false }), .asleep)
        XCTAssertNil(reason(bag { $0.sleepDisabled = false; $0.lidClosed = false }))
        XCTAssertNil(reason(bag { $0.sleepDisabled = false; $0.onCharger = true }))
    }

    func testPausedOrQuit() {
        XCTAssertEqual(reason(bag { $0.app = .off }), .off)
        XCTAssertEqual(reason(bag { $0.app = .off; $0.onCharger = true }), .off)
    }

    func testACrashOfTheAppUnderTheClosedLidDoesNotStopTheWork() {
        XCTAssertNil(reason(bag { $0.app = .gone }))
        XCTAssertEqual(reason(bag { $0.app = .gone; $0.lidClosed = false }), .off, "the lid opens: back to normal")
        XCTAssertEqual(reason(bag { $0.app = .gone; $0.charge = 30 }), .battery(30), "the limits still hold")
        XCTAssertEqual(reason(bag { $0.app = .gone; $0.sleepDisabled = false; $0.onCharger = true }), .off,
                       "nothing to go on with")
    }
}

final class SwitchTests: XCTestCase {
    private func mac(disabled: Bool, closed: Bool = false) -> Reading {
        var mac = Reading()
        mac.sleepDisabled = disabled
        mac.lidClosed = closed
        return mac
    }

    func testTurnsOnOnceThenLeavesItOn() {
        var control = Switch()
        XCTAssertEqual(control.steps(mac(disabled: false), nil), [.keepAwake])
        XCTAssertEqual(control.steps(mac(disabled: true), nil), [])
    }

    func testAClosedLidSleepsAtOnce() {
        var control = Switch()
        _ = control.steps(mac(disabled: true), nil)
        XCTAssertEqual(control.steps(mac(disabled: true, closed: true), .battery(30)), [.allowSleep, .sleepNow])
        XCTAssertEqual(control.steps(mac(disabled: false, closed: true), .battery(30)), [])
    }

    func testTriesAgainUntilTheSwitchIsReallyOff() {
        var control = Switch()
        _ = control.steps(mac(disabled: true), nil)
        XCTAssertEqual(control.steps(mac(disabled: true), .off), [.allowSleep])
        XCTAssertEqual(control.steps(mac(disabled: true), .off), [.allowSleep])
        XCTAssertEqual(control.steps(mac(disabled: false), .off), [])
    }

    func testGivesBackWhatAKilledHelperLeftOn() {
        var control = Switch()
        XCTAssertEqual(control.steps(mac(disabled: true), .off), [.allowSleep])
    }

    func testLeavesAnotherToolsSwitchAlone() {
        var control = Switch()
        XCTAssertEqual(control.steps(mac(disabled: false), .off), [])
        XCTAssertEqual(control.steps(mac(disabled: true), .off), [], "someone else turned it on")
        XCTAssertEqual(control.steps(mac(disabled: true), nil), [])
        XCTAssertEqual(control.steps(mac(disabled: true), .off), [.allowSleep], "ours since the app asked for it")
    }
}
