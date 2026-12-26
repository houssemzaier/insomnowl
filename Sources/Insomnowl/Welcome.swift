import AppKit
import Core
import SwiftUI

@MainActor
final class Welcome: ObservableObject {
    enum Stage: Equatable {
        case install, activate, working, done, failed(String)
    }

    @Published var stage = Stage.install
    @Published var paused = false
    var act: () -> Void = {}
}

struct WelcomeView: View {
    @ObservedObject var model: Welcome
    var icon: NSImage = NSApp.applicationIconImage

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: icon).resizable().frame(width: 128, height: 128)
            Text("Insomnowl").font(.system(size: 28, weight: .bold)).padding(.top, 4)
            Text(t("Close the lid, your Mac keeps working.", "Fermez le capot, votre Mac continue de travailler."))
                .font(.title3).foregroundStyle(.secondary).padding(.top, 2)

            VStack(alignment: .leading, spacing: 12) {
                rule("powerplug.fill", .green, t("On the charger, as long as you like.", "Sur secteur, aussi longtemps que vous voulez."))
                rule("battery.50", .orange, t("On battery, down to \(Rules.lowestCharge)%, while it has a network.",
                                              "Sur batterie, jusqu’à \(Rules.lowestCharge) %, tant qu’il a du réseau."))
                rule("thermometer.medium", .red, t("If it gets too hot, it goes to sleep.", "S’il chauffe trop, il se met en veille."))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.5)))
            .padding(.top, 22)

            Spacer(minLength: 0)
            end
        }
        .multilineTextAlignment(.center)
        .padding(EdgeInsets(top: 30, leading: 32, bottom: 26, trailing: 32))
        .frame(width: 440, height: 500)
    }

    private func rule(_ symbol: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 24)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var end: some View {
        switch model.stage {
        case .install:
            button(t("Install", "Installer"))
            note(t("Copies the owl to Applications. ", "Copie la chouette dans Applications. ") + password)
        case .activate:
            button(t("Turn On", "Activer"))
            note(password)
        case .working:
            ProgressView().controlSize(.small)
            note(t("Installing…", "Installation…")).padding(.bottom, 14)
        case .done:
            HStack(spacing: 6) {
                Image(systemName: model.paused ? "pause.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(model.paused ? .orange : .green)
                Text(model.paused ? t("Paused", "En pause") : t("Installed and on", "Installé et actif")).fontWeight(.semibold)
            }
            HStack(alignment: .bottom, spacing: 8) {
                note(t("Pause it or quit it with this owl, near the clock:",
                       "Pour la pause ou pour quitter, cette chouette près de l’heure :"))
                Image(nsImage: Owl.image(awake: !model.paused)).renderingMode(.template)
            }
            button("OK").padding(.top, 14)
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")")
                .font(.caption).foregroundStyle(.tertiary).padding(.top, 8)
        case .failed(let reason):
            Text(reason).font(.callout).foregroundStyle(.red).lineLimit(4).textSelection(.enabled)
            button(t("Try Again", "Réessayer")).padding(.top, 10)
        }
    }

    /// The password window of macOS 27 replaces the app's own explanation with a warning, so it is announced here.
    private var password: String {
        guard #available(macOS 27, *) else {
            return t("macOS asks for your password, once.", "macOS demande votre mot de passe, une seule fois.")
        }
        return t("macOS asks for your password, once, and warns that Apple could not verify this app: it has no paid signature.",
                 "macOS demande votre mot de passe, une seule fois, et prévient qu’Apple n’a pas pu vérifier cette app : elle n’a pas "
                     + "de signature payante.")
    }

    private func button(_ title: String) -> some View {
        Button(action: model.act) { Text(title).frame(minWidth: 150) }
            .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
    }
}
