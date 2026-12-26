import AppKit
import Core

@MainActor
enum Installer {
    private static let bundle = Bundle.main.bundleURL
    private static let applications = [URL(fileURLWithPath: "/Applications"),
                                       FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]

    /// The helper remembers where the app is, so the app has to live in a place that stays.
    static var isInPlace: Bool { applications.contains { bundle.path.hasPrefix($0.path + "/") } }

    /// Double-clicked in its disk image: copies itself to Applications, opens the copy and leaves.
    static func moveToApplications() throws {
        let older = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0 != .current }
        // Asked to quit, it would give sleep back, and a closed Mac would fall asleep in the middle of its update. Even
        // `forceTerminate` asks first.
        for pid in older.map(\.processIdentifier) where isRunning(pid, as: "Insomnowl") { kill(pid, SIGKILL) }
        let patience = Date(timeIntervalSinceNow: 5)
        while older.contains(where: { !$0.isTerminated }), Date() < patience { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1)) }

        let files = FileManager.default
        // Without the right to write in Applications, an account has an Applications folder of its own.
        let folder = files.isWritableFile(atPath: applications[0].path) ? applications[0] : applications[1]
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent("Insomnowl.app")
        if files.fileExists(atPath: copy.path) { try files.trashItem(at: copy, resultingItemURL: nil) }
        try files.copyItem(at: bundle, to: copy)
        // macOS asked about this download before it opened; without this it would ask the same about the copy.
        run("/usr/bin/xattr", "-dr", "com.apple.quarantine", copy.path)

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = ["--go"]
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: copy, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error { NSAlert(error: error).runModal() }
                NSApp.terminate(nil)
            }
        }
    }

    /// macOS shows its own password window; the app never sees the password.
    static func runAsAdministrator(_ command: String) throws {
        let prompt = t("Insomnowl keeps this Mac awake with the lid closed. Only an administrator can allow that.",
                       "Insomnowl garde ce Mac éveillé capot fermé. Seul un administrateur peut l’autoriser.")
        let script = "do shell script \(quoted(command)) with prompt \(quoted(prompt)) with administrator privileges"
        var failure: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&failure)
        guard let failure else { return }
        if failure[NSAppleScript.errorNumber] as? Int == -128 { throw CancellationError() }
        throw NSError(domain: "Insomnowl", code: 1, userInfo: [
            NSLocalizedDescriptionKey: failure[NSAppleScript.errorMessage] as? String ?? "\(failure)",
        ])
    }

    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    /// Anything that looks like a user, a notification for example, lights the built-in screen again under the lid.
    /// With another screen plugged in, someone may be looking: hands off.
    static func darkenTheScreenUnderTheLid() {
        var displays = [CGDirectDisplayID](repeating: 0, count: 8), count: UInt32 = 0
        CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count)
        let online = displays.prefix(Int(count))
        guard online.allSatisfy({ CGDisplayIsBuiltin($0) != 0 }), online.contains(where: { CGDisplayIsAsleep($0) == 0 })
        else { return }
        run("/usr/bin/pmset", "displaysleepnow")
    }

    private static func run(_ program: String, _ arguments: String...) {
        try? Process.run(URL(fileURLWithPath: program), arguments: arguments).waitUntilExit()
    }
}
