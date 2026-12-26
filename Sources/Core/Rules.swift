import Foundation

/// What this Mac says at one moment. `Mac.read` fills it, the tests write it by hand.
public struct Reading: Equatable {
    public var onCharger = true
    public var charge = 100
    public var lidClosed = false
    /// False with an external screen on the charger: macOS alone then stays awake under the closed lid.
    public var lidCausesSleep = true
    /// macOS's thermal pressure: 0 nominal, 1 moderate, 2 heavy, 3 trapping, 4 sleeping.
    public var heat = 0
    public var online = true
    /// The kernel's own switch, `pmset disablesleep`: while it is on, no sleep at all, lid closed or not.
    public var sleepDisabled = false
    /// Seconds spent asleep since this Mac started.
    public var timeAsleep: TimeInterval = 0
    public var app = AppState.on

    public init() {}
}

/// What the menu bar app asks for.
public enum AppState {
    /// It runs and wants this Mac awake.
    case on
    /// Paused, quit, or never opened.
    case off
    /// It wanted this Mac awake, then ended without a word: a crash or a forced quit.
    case gone
}

/// Why this Mac may sleep.
public enum Reason: Equatable {
    case off, heat, offline, battery(Int)
    /// Closed and asleep on battery: a known network on the way must not wake it in a bag.
    case asleep
}

public struct Rules {
    public static let lowestCharge = 30
    public static let longestOffline: TimeInterval = 5 * 60

    private var lastOnline: TimeInterval?
    /// False at first: a new helper takes over a Mac that works, even when the older one has just given the switch back.
    private var allowedSleep = false

    public init() {}

    /// nil when this Mac must stay awake. `uptime` leaves the time asleep out: that is not time without a network.
    public mutating func reasonToSleep(_ mac: Reading, uptime: TimeInterval) -> Reason? {
        let online = mac.onCharger || mac.online ? uptime : lastOnline ?? uptime
        lastOnline = online
        let reason = reason(mac, offline: uptime - online)
        allowedSleep = reason != nil
        return reason
    }

    private func reason(_ mac: Reading, offline: TimeInterval) -> Reason? {
        switch mac.app {
        case .on: break
        case .off: return .off
        // Under a closed lid the app can only have crashed: the work goes on until the lid opens.
        case .gone: if !mac.lidClosed || !mac.sleepDisabled { return .off }
        }
        // The switch refuses macOS's own emergency sleep too, so heat has to give it back.
        if mac.heat >= (mac.onCharger ? 3 : 2) { return .heat }
        if mac.onCharger { return nil }
        if mac.lidClosed, !mac.sleepDisabled, allowedSleep { return .asleep }
        if offline >= Self.longestOffline { return .offline }
        return mac.charge <= Self.lowestCharge ? .battery(mac.charge) : nil
    }
}

public enum Step: Equatable {
    case keepAwake, allowSleep, sleepNow
}

/// Turns the kernel's switch on and off, and leaves it alone when another tool turned it on.
public struct Switch {
    /// True at first: a helper that was killed may have left the switch on.
    public private(set) var ours = true
    /// The kernel follows `pmset` a moment later: just after `keepAwake` it may still say that sleep is allowed.
    private var turningOn = false
    /// `timeAsleep` when the closed lid was refused its sleep, until that sleep comes.
    private var due: TimeInterval?

    public init() {}

    public mutating func steps(_ mac: Reading, _ reason: Reason?) -> [Step] {
        if reason == nil {
            ours = true
            due = nil
            turningOn = !mac.sleepDisabled
            return turningOn ? [.keepAwake] : []
        }
        if !mac.sleepDisabled, !turningOn { ours = false }
        turningOn = false
        guard ours || !mac.sleepDisabled else { return [] }
        // Giving the switch back does not close a lid again: ask for the sleep that the closed lid was refused. The kernel
        // may say no, for a moment after the switch at least, so ask until this Mac has slept.
        if ours { due = mac.timeAsleep }
        if let before = due, !mac.lidClosed || mac.timeAsleep > before + 1 { due = nil }
        // Without the charger every closed lid means sleep, and the kernel's answer may still be the one of the desk.
        let lidCausesSleep = mac.lidCausesSleep || !mac.onCharger
        return (ours ? [.allowSleep] : []) + (isSleepDue && lidCausesSleep ? [.sleepNow] : [])
    }

    public var isSleepDue: Bool { due != nil }
}
