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
}

func removeItself() {
    for file in [Helper.job, Helper.program, Helper.log] { try? FileManager.default.removeItem(atPath: file) }
    run("/bin/launchctl", "bootout", "system/\(Helper.label)") // ends this process
}

let request = Request { tick() }
let timer = DispatchSource.makeTimerSource(queue: .main)
timer.schedule(deadline: .now(), repeating: 10, leeway: .seconds(1))
timer.setEventHandler { tick() }
timer.resume()
dispatchMain()
