import Foundation
import IOKit
import IOKit.ps
import SystemConfiguration
import notify

/// Reads this Mac's state. Nothing here needs the administrator.
public enum Mac {
    public static func read(app: AppState) -> Reading {
        var mac = Reading()
        mac.app = app
        // No answer for a moment is no reason to fall asleep: the reading then says "on the charger".
        if let power = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let source = IOPSGetProvidingPowerSourceType(power)?.takeUnretainedValue() as String? {
            mac.onCharger = source == kIOPSACPowerValue
            mac.charge = charge(power) ?? 0
        }
        mac.lidClosed = kernel("AppleClamshellState")
        mac.lidCausesSleep = kernel("AppleClamshellCausesSleep")
        mac.sleepDisabled = kernel("SleepDisabled")
        mac.timeAsleep = Clocks.now.asleep
        mac.heat = heat
        mac.online = ["IPv4", "IPv6"].contains {
            SCDynamicStoreCopyValue(nil, "State:/Network/Global/\($0)" as CFString) != nil
        }
        return mac
    }

    private static func charge(_ power: CFTypeRef) -> Int? {
        let sources = IOPSCopyPowerSourcesList(power)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for source in sources {
            let about = IOPSGetPowerSourceDescription(power, source)?.takeUnretainedValue() as? [String: Any]
            if let now = about?[kIOPSCurrentCapacityKey] as? Int, let full = about?[kIOPSMaxCapacityKey] as? Int, full > 0 {
                return now * 100 / full
            }
        }
        return nil
    }

    private static func kernel(_ key: String) -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, key as CFString, nil, 0)?.takeRetainedValue() as? Bool ?? false
    }

    private static let heatToken: Int32 = {
        var token: Int32 = 0
        notify_register_check("com.apple.system.thermalpressurelevel", &token)
        return token
    }()

    private static var heat: Int {
        var level: UInt64 = 0
        notify_get_state(heatToken, &level)
        return Int(level)
    }
}
