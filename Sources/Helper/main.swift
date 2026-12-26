// The part of Insomnowl that runs as root. launchd starts it: insomnowl-helper <path to Insomnowl.app>
// Every ten seconds, and as soon as the app changes its mind, it reads this Mac, decides with Rules, and turns the
// kernel's switch. One line in /var/log/insomnowl.log for each change.
import Core
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
guard CommandLine.arguments.count == 2 else { fatalError("usage: insomnowl-helper <path to Insomnowl.app>") }
let app = CommandLine.arguments[1]
var rules = Rules(), control = Switch(), appSeen = ProcessInfo.processInfo.systemUptime

let time = DateFormatter()
time.locale = Locale(identifier: "en_US_POSIX")
time.dateFormat = "yyyy-MM-dd HH:mm:ss"

func say(_ text: String) { print(time.string(from: Date()), text) }

func run(_ program: String, _ arguments: String...) {
    do {
        let process = try Process.run(URL(fileURLWithPath: program), arguments: arguments)
        process.waitUntilExit()
        if process.terminationStatus != 0 { say("\(program) \(arguments.joined(separator: " ")) failed: \(process.terminationStatus)") }
    } catch { say("\(program): \(error.localizedDescription)") }
}

func tick() {
    let uptime = ProcessInfo.processInfo.systemUptime
    if FileManager.default.fileExists(atPath: app) { appSeen = uptime }
    // Replacing the app with a newer one deletes it for a moment only.
    let deleted = uptime - appSeen > 60

    let mac = Mac.read(app: deleted ? .off : request.state)
    let reason = rules.reasonToSleep(mac, uptime: uptime)
    for step in control.steps(mac, reason) {
        let state = "lid \(mac.lidClosed ? "closed" : "open"), \(mac.onCharger ? "on the charger" : "on battery"), \(mac.charge)%"
        switch step {
        case .keepAwake:
            say("awake (\(state))")
            run("/usr/bin/pmset", "-a", "disablesleep", "1")
        case .allowSleep:
            say("may sleep: \(reason!) (\(state))")
            run("/usr/bin/pmset", "-a", "disablesleep", "0")
        case .sleepNow:
            run("/usr/bin/pmset", "sleepnow")
        }
    }
    if deleted { removeItself() }
    // Once asleep in a bag, it wakes for good only when the lid opens, which may last a few seconds.
    timer.schedule(deadline: .now() + (reason == .asleep && !control.isSleepDue ? 2 : 10), leeway: .seconds(1))
}

func removeItself() {
    for file in [Helper.job, Helper.program, Helper.log] { try? FileManager.default.removeItem(atPath: file) }
    // launchd answers with the signal below: waiting here for the end of launchctl would hold it back.
    _ = try? Process.run(URL(fileURLWithPath: "/bin/launchctl"), arguments: ["bootout", "system/\(Helper.label)"])
}

/// launchd stops the helper when it is replaced, switched off in System Settings, or when the Mac shuts down. macOS keeps
/// the switch even through a restart, so without this the Mac could never sleep again.
func end() {
    if control.ours {
        say("may sleep: the helper was stopped")
        run("/usr/bin/pmset", "-a", "disablesleep", "0")
    }
    exit(0)
}

let timer = DispatchSource.makeTimerSource(queue: .main)
timer.setEventHandler { tick() }
let request = Request { tick() }
signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
termination.setEventHandler { end() }
termination.resume()
// Not a plain `tick()`: until `dispatchMain`, waiting for `pmset` would let the signal in halfway.
timer.schedule(deadline: .now())
timer.resume()
dispatchMain()
