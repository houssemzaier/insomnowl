import Foundation

/// One time the lid was closed, and whether this Mac kept working.
public struct Closure: Codable, Equatable {
    public var at: Date
    public var seconds: Int
    public var onBattery: Bool
    public var secondsAsleep: Int

    public init(at: Date, seconds: Int, onBattery: Bool, secondsAsleep: Int) {
        self.at = at
        self.seconds = seconds
        self.onBattery = onBattery
        self.secondsAsleep = secondsAsleep
    }
}

/// The same moment on macOS's two clocks. Only `total` runs while the Mac sleeps.
public struct Clocks {
    public var date: Date
    public var total: TimeInterval
    public var awake: TimeInterval

    public init(date: Date, total: TimeInterval, awake: TimeInterval) {
        self.date = date
        self.total = total
        self.awake = awake
    }

    public var asleep: TimeInterval { total - awake }

    public static var now: Clocks {
        Clocks(date: Date(), total: TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9,
               awake: TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9)
    }
}

public struct LidWatch {
    private var closed: (clocks: Clocks, onBattery: Bool)?

    public init() {}

    /// Call it every few seconds. Answers once per closed lid, when the lid opens.
    public mutating func see(_ mac: Reading, at now: Clocks = .now) -> Closure? {
        if mac.lidClosed {
            closed = (closed?.clocks ?? now, closed?.onBattery ?? false || !mac.onCharger)
            return nil
        }
        guard let (start, onBattery) = closed else { return nil }
        closed = nil
        let total = now.total - start.total
        return Closure(at: start.date, seconds: Int(total), onBattery: onBattery,
                       secondsAsleep: Int(now.asleep - start.asleep))
    }
}
