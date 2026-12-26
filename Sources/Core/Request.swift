import Foundation
import notify

/// How the app tells the helper what it wants: one number, 0 or the app's process id, that macOS keeps while either of
/// them runs (see `man 3 notify`). So a crash of the app loses nothing, and the helper has no door to defend: any
/// process can write this number, and the worst it can do is keep the Mac awake within the rules.
public final class Request {
    private let name: String
    private let appName: String
    private var token: Int32 = 0

    /// `changed` runs on the main queue each time the number is written.
    public init(name: String = "io.github.houssemzaier.insomnowl.request", appName: String = "Insomnowl",
                changed: (() -> Void)? = nil) {
        self.name = name
        self.appName = appName
        if let changed {
            notify_register_dispatch(name, &token, .main) { _ in changed() }
        } else {
            notify_register_check(name, &token)
        }
    }

    deinit { notify_cancel(token) }

    public var pid: pid_t {
        get {
            var number: UInt64 = 0
            notify_get_state(token, &number)
            return pid_t(truncatingIfNeeded: number)
        }
        set {
            notify_set_state(token, UInt64(newValue))
            notify_post(name)
        }
    }

    public var state: AppState {
        let pid = self.pid
        guard pid > 0 else { return .off }
        return isRunning(pid, as: appName) ? .on : .gone
    }
}

/// To ask before any signal: the pid of an app that has just quit is -1, and `kill` takes -1 for everything this user runs.
public func isRunning(_ pid: pid_t, as name: String) -> Bool {
    var running = [CChar](repeating: 0, count: 64)
    return pid > 0 && proc_name(pid, &running, UInt32(running.count)) > 0 && String(cString: running) == name
}
