#if DEBUG
import AppKit
import Core
import SwiftUI

/// swift run Insomnowl --render <folder>: the app's pictures without opening it, for the README, the installer's
/// background, and a look at both languages.
@MainActor
struct Render {
    let folder: URL
    private let icon = NSImage(contentsOfFile: "Resources/AppIcon.icns") ?? NSImage()

    func all() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared
        for language in ["en", "fr"] {
            french = language == "fr"
            for (name, stage) in [("install", Welcome.Stage.install), ("activate", .activate), ("working", .working), ("done", .done), ("paused", .done),
                                  ("failed", .failed("launchctl: Bootstrap failed: 5: Input/output error"))] {
                let model = Welcome()
                model.stage = stage
                model.paused = name == "paused"
                for look in [NSAppearance.Name.aqua, .darkAqua] {
                    try write(WelcomeView(model: model, icon: icon).background(Color(nsColor: .windowBackgroundColor)), look,
                              "window-\(name)-\(language)\(look == .aqua ? "" : "-dark")")
                }
            }
        }
        try write(MenuBarOwls(), .aqua, "owls")
        try write(InstallerBackground(), .aqua, "dmg-background@2x", opaque: true)
        try write(InstallerBackground(), .aqua, "dmg-background", scale: 1, opaque: true)
    }

    private func write(_ view: some View, _ look: NSAppearance.Name, _ name: String, scale: CGFloat = 2,
                       opaque: Bool = false) throws {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: look)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let size = host.bounds.size
        guard let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                             bitsPerSample: 8, samplesPerPixel: opaque ? 3 : 4, hasAlpha: !opaque, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32) else { return }
        picture.size = size
        host.cacheDisplay(in: host.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(name + ".png"))
    }
}

/// Both owls of the menu bar, on a light and a dark one, at their size and larger.
private struct MenuBarOwls: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach([false, true], id: \.self) { dark in
                HStack(spacing: 24) {
                    ForEach([18.0, 108], id: \.self) { size in
                        ForEach([true, false], id: \.self) { awake in
                            Image(nsImage: Owl.image(awake: awake)).renderingMode(.template).resizable().frame(width: size, height: size)
                        }
                    }
                }
                .foregroundStyle(dark ? .white : .black).padding(20).background(dark ? Color(white: 0.15) : Color(white: 0.95))
            }
        }
    }
}

/// The window of the .dmg, 920 x 436 because Finder on macOS 27 opens every disk image at that size. The two icons go
/// on either side of the arrow: Resources/dmg-layout.DS_Store places them.
private struct InstallerBackground: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.40, green: 0.47, blue: 0.86), Color(red: 0.36, green: 0.36, blue: 0.68)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 6) {
                Text("Double-click the owl to install it").font(.system(size: 26, weight: .bold))
                Text("or drag it onto Applications, then open it there").font(.system(size: 15, weight: .medium))
            }
            .frame(width: 920).padding(.top, 26)
            Path { arrow in
                arrow.move(to: CGPoint(x: 388, y: 178))
                arrow.addLine(to: CGPoint(x: 526, y: 178))
                arrow.move(to: CGPoint(x: 504, y: 160))
                arrow.addLine(to: CGPoint(x: 526, y: 178))
                arrow.addLine(to: CGPoint(x: 504, y: 196))
            }
            .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            Rectangle().fill(.white.opacity(0.4)).frame(width: 800, height: 1).padding(.leading, 60).padding(.top, 270)
            VStack(alignment: .leading, spacing: 11) {
                step(1, "Type your Mac's password when macOS asks, only once.",
                     "It lets the owl keep this Mac awake with the lid closed.")
                step(2, "Close the lid.", "Your Mac keeps working, on the charger or on battery.")
                step(3, "The owl lives at the top of the screen, near the clock.", "Click it to pause or to quit.")
                Text("If macOS stops it the first time: click Done, then System Settings > Privacy & Security > Open Anyway.")
                    .font(.system(size: 12)).opacity(0.85).padding(.top, 2)
            }
            .padding(.leading, 60).padding(.top, 284)
        }
        .foregroundStyle(.white)
        .frame(width: 920, height: 436)
    }

    private func step(_ number: Int, _ bold: String, _ rest: String) -> some View {
        HStack(spacing: 11) {
            Text("\(number)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 0.33, green: 0.36, blue: 0.70))
                .frame(width: 19, height: 19).background(Circle().fill(.white))
            (Text(bold).bold() + Text(" " + rest)).font(.system(size: 13.5))
        }
    }
}
#endif
