import AppKit
import Core
import ServiceManagement
import SwiftUI

/// The owl in the menu bar. While it runs and is not paused, the helper keeps this Mac awake.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let helper = Helper(app: Bundle.main.bundlePath)
    private let request = Request()
    private var rules = Rules(), lid = LidWatch()
    private var mac = Reading(), reason: Reason?
    private var owl: NSStatusItem?
    private var termination: DispatchSourceSignal?
    private var activity: NSObjectProtocol?
    private var sessionEnds = false

    private let welcome = Welcome()
    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(model: welcome)))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.title = "Insomnowl"
        window.delegate = self
        window.center()
        return window
    }()

    private var paused: Bool {
        get { UserDefaults.standard.bool(forKey: "paused") }
        set {
            UserDefaults.standard.set(newValue, forKey: "paused")
            welcome.paused = newValue
        }
    }

    private var lastClosure: Closure? {
        get { UserDefaults.standard.data(forKey: "lastClosure").flatMap { try? JSONDecoder().decode(Closure.self, from: $0) } }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "lastClosure") }
    }

    // MARK: Start and end

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `killall Insomnowl` from far away is a normal end: this Mac may sleep again.
        signal(SIGTERM, SIG_IGN)
        termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        termination?.setEventHandler { NSApp.terminate(nil) }
        termination?.resume()

        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(willPowerOff),
                                                          name: NSWorkspace.willPowerOffNotification, object: nil)

        welcome.act = { [weak self] in self?.act() }
        welcome.paused = paused
        // The copy in Applications goes on where the one in the disk image stopped, without another click.
        let go = CommandLine.arguments.contains("--go")
        if !Installer.isInPlace {
            show(.install)
        } else if !helper.isInstalled {
            show(.activate)
        } else {
            start()
            if go { show(.done) }
            return
        }
        if go { act() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // At a logout or a restart macOS quits every app first: asking for sleep now would stop a closed Mac halfway.
        if request.pid == getpid(), !sessionEnds { request.pid = 0 }
    }

    @objc private func willPowerOff() { sessionEnds = true }

    /// Opened again while it runs: show where it lives.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show(owl == nil ? welcome.stage : .done)
        return false
    }

    func windowWillClose(_ notification: Notification) {
        if owl == nil { NSApp.terminate(nil) }
    }

    // MARK: The window

    private func show(_ stage: Welcome.Stage) {
        welcome.stage = stage
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func act() {
        if welcome.stage == .done { return window.close() }
        welcome.stage = .working
        // The window draws itself before the copy or the password holds everything.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            do {
                if Installer.isInPlace { try activate() } else { try Installer.moveToApplications() }
            } catch is CancellationError {
                welcome.stage = .activate
            } catch {
                welcome.stage = .failed(error.localizedDescription)
            }
        }
    }

    private func activate() throws {
        request.pid = getpid() // The new helper reads it as soon as it starts.
        try Installer.runAsAdministrator(helper.installCommand())
        try? SMAppService.mainApp.register()
        paused = false
        start()
        welcome.stage = .done
    }

    // MARK: The owl

    private func start() {
        if owl == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.menu = NSMenu()
            item.menu?.delegate = self
            owl = item
            // macOS slows down the timers of an app without a window.
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                             reason: "Watching the lid")
            let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.look() }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
        ask()
    }

    private func ask() {
        request.pid = paused ? 0 : getpid()
        look()
        // The helper answers within a second.
        for delay in [0.5, 1.5, 3] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.look() } }
    }

    private func look() {
        mac = Mac.read(app: paused ? .off : .on)
        reason = rules.reasonToSleep(mac, uptime: ProcessInfo.processInfo.systemUptime)
        if let closure = lid.see(mac) { lastClosure = closure }
        if mac.lidClosed, mac.sleepDisabled { Installer.darkenTheScreenUnderTheLid() }
        let awake = mac.sleepDisabled && !paused
        owl?.button?.image = Owl.image(awake: awake)
        owl?.button?.toolTip = "Insomnowl: " + status(mac, reason)
        owl?.button?.setAccessibilityLabel("Insomnowl, " + status(mac, reason))
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        look()
        menu.removeAllItems()
        menu.addItem(withTitle: status(mac, reason), action: nil, keyEquivalent: "")
        if let lastClosure { menu.addItem(withTitle: lastClosure.text(), action: nil, keyEquivalent: "") }
        if helperIsSilent(mac, reason) { add(t("Repair…", "Réparer…"), #selector(repair), to: menu) }
        menu.addItem(.separator())
        add(t("Keep Working with the Lid Closed", "Continuer capot fermé"), #selector(togglePause), to: menu, on: !paused)
        add(t("Open at Login", "Ouvrir à la connexion"), #selector(toggleLogin), to: menu,
            on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add(t("About Insomnowl", "À propos d’Insomnowl"), #selector(about), to: menu)
        add(t("Quit Insomnowl", "Quitter Insomnowl"), #selector(quit), to: menu, key: "q")
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu, on: Bool = false, key: String = "") {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        item.state = on ? .on : .off
    }

    @objc private func togglePause() {
        paused.toggle()
        ask()
    }

    @objc private func toggleLogin() {
        let login = SMAppService.mainApp
        do {
            if login.status == .enabled { try login.unregister() } else { try login.register() }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func about() { show(.done) }

    @objc private func quit() {
        sessionEnds = false // A logout that was cancelled says nothing about this one.
        NSApp.terminate(nil)
    }

    @objc private func repair() {
        show(.activate)
        act()
    }
}
