import XCTest
@testable import Core

/// On the Mac that runs the tests: what the app reads is what Apple's own tools say.
final class MacTests: XCTestCase {
    private func run(_ command: String) throws -> String {
        let shell = Process(), out = Pipe()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", command]
        shell.standardOutput = out
        try shell.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        shell.waitUntilExit()
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func testReadsWhatApplesToolsSay() throws {
        let mac = Mac.read(app: .off)
        XCTAssertEqual(mac.app, .off)
        XCTAssertEqual(mac.onCharger, try run("pmset -g ps").contains("'AC Power'"))
        XCTAssertEqual(mac.sleepDisabled, try run("pmset -g | awk '/SleepDisabled/ {print $2}'") == "1")
        XCTAssertEqual(mac.lidClosed, try run("ioreg -r -k AppleClamshellState -d 1").contains("\"AppleClamshellState\" = Yes"))
        XCTAssertEqual(mac.lidCausesSleep, try run("ioreg -r -k AppleClamshellState -d 1").contains("\"AppleClamshellCausesSleep\" = Yes"))
        XCTAssertEqual("\(mac.heat)", try run("notifyutil -g com.apple.system.thermalpressurelevel | awk '{print $2}'"))
        XCTAssertEqual(mac.online, try run("route -n get default 2>/dev/null; route -n get -inet6 default 2>/dev/null").contains("interface:"))
        let charge = try run("pmset -g batt | sed -n 's/.*[^0-9]\\([0-9]*\\)%.*/\\1/p' | head -1")
        XCTAssertEqual(mac.charge, Int(charge) ?? 0)
    }
}

final class IsRunningTests: XCTestCase {
    func testOnlyARunningProcessOfThatName() {
        let own = ProcessInfo.processInfo.processName
        XCTAssertTrue(isRunning(getpid(), as: own))
        XCTAssertFalse(isRunning(getpid(), as: "Insomnowl"), "the number now belongs to another program")
    }

    /// `kill` takes 0 and negative numbers for whole groups of programs, and -1 for all of them.
    func testNeverANumberThatMeansSeveralPrograms() {
        for pid: pid_t in [0, -1, -getpid()] {
            XCTAssertFalse(isRunning(pid, as: ProcessInfo.processInfo.processName))
            XCTAssertFalse(isRunning(pid, as: ""))
        }
    }
}

final class RequestTests: XCTestCase {
    private let channel = "io.github.houssemzaier.insomnowl.test.\(UUID().uuidString)"
    private lazy var ownName = ProcessInfo.processInfo.processName

    func testTheHelperSeesWhatTheAppAsksFor() {
        let app = Request(name: channel, appName: ownName), helper = Request(name: channel, appName: ownName)
        XCTAssertEqual(helper.state, .off, "nothing asked yet")
        app.pid = getpid()
        XCTAssertEqual(helper.state, .on)
        app.pid = 0
        XCTAssertEqual(helper.state, .off)
    }

    func testACrashedAppIsGoneNotOff() throws {
        let app = Request(name: channel, appName: "sleep"), helper = Request(name: channel, appName: "sleep")
        let process = try Process.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["60"])
        app.pid = process.processIdentifier
        XCTAssertEqual(helper.state, .on)
        process.terminate()
        process.waitUntilExit()
        XCTAssertEqual(helper.state, .gone)
    }

    func testAnotherProgramWithTheSameNumberIsNotTheApp() {
        let helper = Request(name: channel, appName: "Insomnowl")
        helper.pid = getpid()
        XCTAssertEqual(helper.state, .gone)
    }

    func testTheHelperIsToldAtOnce() {
        let told = expectation(description: "told")
        let helper = Request(name: channel, appName: ownName) { told.fulfill() }
        let app = Request(name: channel, appName: ownName)
        app.pid = getpid()
        wait(for: [told], timeout: 2)
        XCTAssertEqual(helper.state, .on)
    }
}
