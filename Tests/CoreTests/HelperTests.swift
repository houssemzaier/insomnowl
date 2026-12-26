import XCTest
@testable import Core

final class HelperTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("It's an owl \(UUID().uuidString)")
    private lazy var app = folder.appendingPathComponent("Insomnowl.app").path

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(atPath: app + "/Contents/Helpers", withIntermediateDirectories: true)
        try Data("a helper".utf8).write(to: URL(fileURLWithPath: app + "/Contents/Helpers/insomnowl-helper"))
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func shell(_ arguments: [String]) throws -> (status: Int32, out: String) {
        let shell = Process(), out = Pipe()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = arguments
        shell.standardOutput = out
        shell.standardError = out
        try shell.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        shell.waitUntilExit()
        return (shell.terminationStatus, text)
    }

    func testLaunchdKeepsItRunningForThisApp() {
        let job = Helper(app: app).description
        XCTAssertEqual(job["Label"] as? String, Helper.label)
        XCTAssertEqual(job["ProgramArguments"] as? [String], [Helper.program, app])
        XCTAssertEqual(job["RunAtLoad"] as? Bool, true)
        XCTAssertEqual(job["KeepAlive"] as? Bool, true)
    }

    func testTheCommandIsValidShellEvenWithAnApostropheInThePath() throws {
        let command = try Helper(app: app).installCommand()
        XCTAssertEqual(try shell(["-n", "-c", command]).status, 0)
        XCTAssertEqual(try shell(["-c", "cat " + Helper.quoted(app + "/Contents/Helpers/insomnowl-helper")]).out, "a helper")
    }

    /// The same command in a folder that stands for the disk, with tools that need no rights and change nothing here.
    private func rehearse(tamper: Bool = false, failing: String = "-") throws -> (status: Int32, out: String, disk: URL) {
        let disk = folder.appendingPathComponent("disk"), tools = folder.appendingPathComponent("tools")
        for path in ["Library/LaunchDaemons", "Library/PrivilegedHelperTools"] {
            try FileManager.default.createDirectory(at: disk.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let fakes = [
            // install -d …, or install -m 700 -o root -g wheel <from> <to>
            "install": "[ \"$1\" = -d ] || { cp \"$7\" \"$8\"; \(tamper ? "echo more >> \"$8\"" : ":"); }",
            "chown": ":",
            "launchctl": "echo \"$1 $2 $3\" >> \(Helper.quoted(disk.path))/launchctl; [ \"$1\" != print ] && [ \"$1\" != \(failing) ]",
            "pmset": "echo \"$*\" >> \(Helper.quoted(disk.path))/pmset",
        ]
        for (name, body) in fakes {
            let file = tools.appendingPathComponent(name)
            try Data("#!/bin/sh\n\(body)\n".utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        let command = try Helper(app: app).installCommand()
            .replacingOccurrences(of: "\nPATH=", with: "\nPATH=\(Helper.quoted(tools.path)):")
            .replacingOccurrences(of: "/Library/", with: "Library/")
        let result = try shell(["-c", "cd \(Helper.quoted(disk.path)) && \(command)"])
        return (result.status, result.out, disk)
    }

    func testInstallsTheHelperAndStartsIt() throws {
        let (status, out, disk) = try rehearse()
        XCTAssertEqual(status, 0, out)
        XCTAssertEqual(try String(contentsOf: disk.appendingPathComponent(Helper.program), encoding: .utf8), "a helper")
        XCTAssertEqual(NSDictionary(contentsOf: disk.appendingPathComponent(Helper.job)), Helper(app: app).description)
        let calls = try String(contentsOf: disk.appendingPathComponent("launchctl"), encoding: .utf8)
        XCTAssertTrue(calls.hasSuffix("bootstrap system Library/LaunchDaemons/\(Helper.label).plist\n"), calls)
        XCTAssertTrue(calls.contains("bootout system/\(Helper.label)"), "an older helper is stopped first")
        let program = try FileManager.default.attributesOfItem(atPath: disk.appendingPathComponent(Helper.program).path)
        XCTAssertEqual(program[.posixPermissions] as? Int, 0o755, "the app compares it with its own")
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.appendingPathComponent("pmset").path), "the switch is the helper's")
    }

    func testRefusesAHelperChangedOnTheWay() throws {
        let (status, _, disk) = try rehearse(tamper: true)
        XCTAssertNotEqual(status, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.appendingPathComponent(Helper.program).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.appendingPathComponent("launchctl").path), "nothing started")
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.appendingPathComponent(Helper.program + ".new").path), "no copy left")
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.appendingPathComponent("pmset").path), "the older helper still runs")
    }

    func testAnInstallThatFailsLetsThisMacSleep() throws {
        let (status, _, disk) = try rehearse(failing: "bootstrap")
        XCTAssertNotEqual(status, 0)
        XCTAssertEqual(try String(contentsOf: disk.appendingPathComponent("pmset"), encoding: .utf8), "-a disablesleep 0\n")
    }

    func testAVariableOfTheSessionDoesNotReachPerl() throws {
        setenv("PERL5OPT", "-Mnothing_of_that_name", 1)
        defer { unsetenv("PERL5OPT") }
        let (status, out, _) = try rehearse()
        XCTAssertEqual(status, 0, out)
    }

    func testIsNotInstalledOnAMacThatNeverSawIt() {
        XCTAssertFalse(Helper(app: app).isInstalled)
    }
}

final class TextsTests: XCTestCase {
    override func tearDown() { french = false }

    func testTheMenuSaysWhatTheKernelReallyDoes() {
        var mac = Reading()
        XCTAssertEqual(status(mac, nil), "Its helper does not answer")
        mac.onCharger = false
        mac.online = false
        XCTAssertEqual(status(mac, nil), "No network for 5 minutes: this Mac may sleep", "the helper counted before the app")
        mac.sleepDisabled = true
        XCTAssertEqual(status(mac, nil), "Awake, even with the lid closed")
        XCTAssertEqual(status(mac, .battery(30)), "Battery at 30%: this Mac may sleep")
        french = true
        XCTAssertEqual(status(mac, nil), "Éveillé, même capot fermé")
    }

    func testTheLastClosedLid() {
        let french24h = Locale(identifier: "fr_FR"), noon = Calendar.current.startOfDay(for: Date()) + 12 * 3600
        let awake = Closure(at: noon, seconds: 585, onBattery: true, secondsAsleep: 0)
        XCTAssertEqual(awake.text(in: french24h), "Lid closed at 12:00, 9 min on battery: stayed awake")
        french = true
        XCTAssertEqual(awake.text(in: french24h), "Capot fermé à 12:00, 9 min sur batterie : resté éveillé")
        let slept = Closure(at: Date(timeIntervalSince1970: 1_800_000_000), seconds: 9000, onBattery: false, secondsAsleep: 60)
        XCTAssertTrue(slept.text(in: french24h).hasPrefix("Capot fermé le 15 janv. à "), slept.text(in: french24h))
        XCTAssertTrue(slept.text(in: french24h).hasSuffix(", 2 h sur secteur : endormi"))
    }
}
