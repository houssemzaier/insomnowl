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
        var asleep = Rules()
        XCTAssertEqual(asleep.reasonToSleep(bag { $0.online = false; $0.charge = 30 }, uptime: 0), .battery(30))
        XCTAssertEqual(asleep.reasonToSleep(bag { $0.sleepDisabled = false }, uptime: 10), .asleep, "a known network on the way")
        XCTAssertEqual(asleep.reasonToSleep(bag { $0.sleepDisabled = false }, uptime: 20), .asleep)
        var opened = asleep, charged = asleep
        XCTAssertNil(opened.reasonToSleep(bag { $0.sleepDisabled = false; $0.lidClosed = false }, uptime: 30))
        XCTAssertNil(charged.reasonToSleep(bag { $0.sleepDisabled = false; $0.onCharger = true }, uptime: 30))
    }

    /// The older helper has just given the switch back, under the closed lid.
    func testANewHelperGoesOnWithTheWork() {
        var rules = Rules(), control = Switch()
        let updated = bag { $0.sleepDisabled = false }
        let reason = rules.reasonToSleep(updated, uptime: 0)
        XCTAssertNil(reason)
        XCTAssertEqual(control.steps(updated, reason), [.keepAwake])
        XCTAssertNil(rules.reasonToSleep(updated, uptime: 0.1), "the kernel has not followed yet")
        XCTAssertNil(rules.reasonToSleep(bag(), uptime: 10))
        XCTAssertEqual(rules.reasonToSleep(bag { $0.charge = 30 }, uptime: 20), .battery(30), "the limits still hold")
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
    private func mac(disabled: Bool, closed: Bool = false, timeAsleep: TimeInterval = 0) -> Reading {
        var mac = Reading()
        mac.sleepDisabled = disabled
        mac.lidClosed = closed
        mac.timeAsleep = timeAsleep
        return mac
    }

    func testTurnsOnOnceThenLeavesItOn() {
        var control = Switch()
        XCTAssertEqual(control.steps(mac(disabled: false), nil), [.keepAwake])
        XCTAssertEqual(control.steps(mac(disabled: true), nil), [])
    }

    func testAClosedLidIsAskedToSleepUntilItDoes() {
        var control = Switch()
        _ = control.steps(mac(disabled: true, timeAsleep: 900), nil)
        XCTAssertEqual(control.steps(mac(disabled: true, closed: true, timeAsleep: 900), .battery(30)), [.allowSleep, .sleepNow])
        XCTAssertEqual(control.steps(mac(disabled: false, closed: true, timeAsleep: 900), .asleep), [.sleepNow], "refused once")
        XCTAssertTrue(control.isSleepDue)
        XCTAssertEqual(control.steps(mac(disabled: false, closed: true, timeAsleep: 960), .asleep), [], "it slept a minute")
        XCTAssertFalse(control.isSleepDue)
        XCTAssertEqual(control.steps(mac(disabled: false, closed: true, timeAsleep: 960), .asleep), [], "macOS wakes it as it likes")
    }

    func testNoSleepIsDueOnceTheLidIsOpen() {
        var control = Switch()
        XCTAssertEqual(control.steps(mac(disabled: true, closed: true), .off), [.allowSleep, .sleepNow])
        XCTAssertEqual(control.steps(mac(disabled: false), .off), [])
        XCTAssertEqual(control.steps(mac(disabled: false, closed: true), .off), [], "closed again: macOS puts it to sleep")
    }

    func testPausedAtADeskWithAnExternalScreenItStaysAwakeAsMacOSWould() {
        var control = Switch(), desk = mac(disabled: true, closed: true)
        desk.lidCausesSleep = false
        _ = control.steps(desk, nil)
        XCTAssertEqual(control.steps(desk, .off), [.allowSleep])
        desk.sleepDisabled = false
        XCTAssertEqual(control.steps(desk, .off), [])
        desk.onCharger = false
        XCTAssertEqual(control.steps(desk, .off), [.sleepNow], "taken away from the desk, whatever the kernel still says")
    }

    func testPausedBeforeTheKernelHasFollowed() {
        var control = Switch()
        XCTAssertEqual(control.steps(mac(disabled: false), .off), [])
        XCTAssertEqual(control.steps(mac(disabled: false), nil), [.keepAwake])
        XCTAssertEqual(control.steps(mac(disabled: false), .off), [.allowSleep], "it is about to turn on")
        XCTAssertTrue(control.ours)
        var late = control
        XCTAssertEqual(late.steps(mac(disabled: true), .off), [.allowSleep], "it did")
        XCTAssertEqual(control.steps(mac(disabled: false), .off), [])
        XCTAssertFalse(control.ours)
    }

    func testAskedToSleepThenOnAgain() {
        var control = Switch()
        XCTAssertEqual(control.steps(mac(disabled: true, closed: true), .off), [.allowSleep, .sleepNow])
        XCTAssertEqual(control.steps(mac(disabled: false, closed: true), nil), [.keepAwake])
        XCTAssertFalse(control.isSleepDue)
        XCTAssertEqual(control.steps(mac(disabled: true, closed: true), nil), [])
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
        XCTAssertEqual(control.steps(mac(disabled: true, closed: true), .off), [])
        XCTAssertFalse(control.ours, "a helper that ends leaves it on too")
        XCTAssertEqual(control.steps(mac(disabled: true), nil), [])
        XCTAssertEqual(control.steps(mac(disabled: true), .off), [.allowSleep], "ours since the app asked for it")
    }
}
