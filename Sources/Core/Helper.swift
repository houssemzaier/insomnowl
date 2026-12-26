import CryptoKit
import Foundation

/// The small program that runs as root, because only root can turn the kernel's switch. The app installs it once, with
/// the administrator's password, in folders that only root can write to.
public struct Helper {
    public static let label = "io.github.houssemzaier.insomnowl.helper"
    public static let program = "/Library/PrivilegedHelperTools/\(label)"
    public static let job = "/Library/LaunchDaemons/\(label).plist"
    public static let log = "/var/log/insomnowl.log"
    /// The shell script this app grew out of. It turns the same switch, so the two would fight.
    private static let older = "iris-hub.lid-awake.daemon"

    /// The app it works for: once this app is deleted, the helper removes itself.
    private let app: String

    public init(app: String) { self.app = app }

    private var bundled: String { app + "/Contents/Helpers/insomnowl-helper" }

    /// What launchd reads.
    var description: NSDictionary {
        ["Label": Self.label, "ProgramArguments": [Self.program, app], "RunAtLoad": true, "KeepAlive": true,
         "StandardOutPath": Self.log, "StandardErrorPath": Self.log,
         "AssociatedBundleIdentifiers": ["io.github.houssemzaier.insomnowl"]]
    }

    /// False as well after an update that brings another helper.
    public var isInstalled: Bool {
        FileManager.default.contentsEqual(atPath: bundled, andPath: Self.program)
            && NSDictionary(contentsOfFile: Self.job) == description
    }

    /// Everything that runs with the administrator's password. The helper is copied first and checked after, where
    /// nothing but root can touch it any more. If a step fails, no copy stays behind, and this Mac may sleep again
    /// unless the older helper still runs.
    public func installCommand() throws -> String {
        let program = try Data(contentsOf: URL(fileURLWithPath: bundled))
        let hash = SHA256.hash(data: program).map { String(format: "%02x", $0) }.joined()
        let job = try PropertyListSerialization.data(fromPropertyList: description, format: .xml, options: 0)
        return """
        set -e
        PATH=/usr/bin:/bin:/usr/sbin:/sbin
        stopped=
        trap 'code=$?; rm -f \(Self.program).new; [ $code = 0 ] || [ -z "$stopped" ] || pmset -a disablesleep 0; exit $code' EXIT
        install -d -m 1755 -o root -g wheel /Library/PrivilegedHelperTools
        install -m 700 -o root -g wheel \(Self.quoted(bundled)) \(Self.program).new
        echo '\(hash)  \(Self.program).new' | env -i PATH="$PATH" shasum -a 256 -c - > /dev/null
        chmod 755 \(Self.program).new
        stopped=yes
        for label in \(Self.older) \(Self.label); do
          launchctl bootout system/$label 2> /dev/null || true
          for i in $(seq 50); do launchctl print system/$label > /dev/null 2>&1 || break; sleep 0.2; done
          rm -f /Library/LaunchDaemons/$label.plist
        done
        mv -f \(Self.program).new \(Self.program)
        echo \(job.base64EncodedString()) | base64 -D > \(Self.job)
        chown root:wheel \(Self.job)
        chmod 644 \(Self.job)
        launchctl bootstrap system \(Self.job)
        """
    }

    static func quoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
