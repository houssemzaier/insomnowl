import AppKit
import Core

// Prints what the app runs as root, to read it or to run it by hand: sudo sh -c "$(…/Insomnowl --install-command)"
if CommandLine.arguments.contains("--install-command") {
    print(try Helper(app: Bundle.main.bundlePath).installCommand())
    exit(0)
}
#if DEBUG
if let folder = CommandLine.arguments.dropFirst(2).first, CommandLine.arguments[1] == "--render" {
    try MainActor.assumeIsolated { try Render(folder: URL(fileURLWithPath: folder)).all() }
    exit(0)
}
#endif

let controller = MainActor.assumeIsolated { AppController() }
NSApplication.shared.delegate = controller
NSApplication.shared.run()
