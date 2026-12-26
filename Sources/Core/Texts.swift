import Foundation

/// The app speaks English or French, whichever comes first in the Mac's languages.
public var french = Bundle.main.preferredLocalizations.first?.hasPrefix("fr") ?? false

public func t(_ english: String, _ inFrench: String) -> String { french ? inFrench : english }

/// This Mac should be awake and is not. An app that has just started counts its own minutes without a network, so the
/// helper may have let the Mac sleep before the app knows why: that is no silence.
public func helperIsSilent(_ mac: Reading, _ reason: Reason?) -> Bool {
    reason == nil && !mac.sleepDisabled && (mac.onCharger || mac.online)
}

/// The first line of the menu. `reason` is why this Mac may sleep, `mac.sleepDisabled` is what the kernel really does.
public func status(_ mac: Reading, _ reason: Reason?) -> String {
    switch reason {
    case nil where mac.sleepDisabled: return t("Awake, even with the lid closed", "Éveillé, même capot fermé")
    case nil where helperIsSilent(mac, reason): return t("Its helper does not answer", "Sa partie système ne répond pas")
    case .off: return t("Paused: this Mac sleeps as usual", "En pause : ce Mac s’endort normalement")
    case .heat: return t("Too hot: this Mac may sleep", "Trop chaud : ce Mac peut s’endormir")
    case .offline, nil: return t("No network for 5 minutes: this Mac may sleep",
                            "Sans réseau depuis 5 minutes : ce Mac peut s’endormir")
    case .battery(let charge): return t("Battery at \(charge)%: this Mac may sleep",
                                        "Batterie à \(charge) % : ce Mac peut s’endormir")
    case .asleep: return t("Asleep until the lid opens", "Endormi jusqu’à l’ouverture du capot")
    }
}

extension Closure {
    /// "Lid closed at 14:02, 9 min on battery: stayed awake"
    public func text(in locale: Locale = french ? Locale(identifier: "fr_FR") : .current) -> String {
        let time = at.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale))
        let day = at.formatted(Date.FormatStyle(locale: locale).day().month(.abbreviated))
        let today = Calendar.current.isDateInToday(at)
        let when = today ? t("at \(time)", "à \(time)") : t("on \(day) at \(time)", "le \(day) à \(time)")
        let length = seconds < 120 ? "\(seconds) s" : seconds < 7200 ? "\(seconds / 60) min" : "\(seconds / 3600) h"
        let power = onBattery ? t("on battery", "sur batterie") : t("on the charger", "sur secteur")
        // Two clocks read one after the other never agree to the second.
        let end = secondsAsleep < 3 ? t(": stayed awake", " : resté éveillé") : t(": fell asleep", " : endormi")
        return t("Lid closed", "Capot fermé") + " \(when), \(length) \(power)" + end
    }
}
