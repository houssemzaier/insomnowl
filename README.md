<img src="Resources/AppIcon.svg" width="140" alt="An owl, wide awake, standing on a closed MacBook">

# Insomnowl

Close the lid, your Mac keeps working. No external screen, no keyboard, no charger needed.

A MacBook normally falls asleep a few seconds after its lid closes. Insomnowl is a small owl in the menu bar, near the
clock, that keeps it awake: a long build, a download, or a coding agent you follow from your phone goes on.

<img src="docs/menu.png" width="342" alt="The owl's menu near the clock: Awake, even with the lid closed">

## Install

<img src="docs/installer.png" width="690" alt="The installer: double-click the owl, or drag it onto Applications">

1. Open `Insomnowl.dmg` and double-click the owl.
2. Click **Install**, then type your Mac's password when macOS asks. It asks once.
3. Close the lid.

The owl near the clock pauses it or quits it. Its eyes are open while the Mac stays awake, closed when it may sleep.
It needs macOS 13 or later, on Apple silicon or Intel, and speaks English and French.

**If macOS says it could not verify the app:** click **Done**, not Move to Trash, then open System Settings > Privacy & Security and click
**Open Anyway**. It happens once per download, because the app is not signed with a paid Apple Developer account.

**The password window of macOS 27** asks to "allow administrator access for Insomnowl" and adds that Apple could not verify
the app, for the same reason. Its button is **Allow Access**.

**If the menu says that its helper does not answer:** open System Settings > General > Login Items & Extensions, allow
Insomnowl in the background, then choose **Repair…** in the menu.

## When it lets the Mac sleep

| | Lid open or closed |
| :-- | :-- |
| On the charger | never, unless the Mac gets very hot |
| On battery | at 30 %, after 5 minutes without a network, or as soon as it heats up |
| Paused or quit | whenever macOS wants, as before |

These limits are for a Mac forgotten in a bag: outside, it loses the Wi-Fi and falls asleep after five minutes. Once
asleep on battery with its lid closed, it stays asleep until the lid opens or the charger comes back.

## How it works

`caffeinate` and most apps of this kind stop a Mac from sleeping when nobody uses it, but a closed lid ignores them.
The kernel has one switch that refuses every sleep, `pmset disablesleep`, and only root can turn it.

- **The app** shows the owl and tells the helper what you want, through a Darwin notification.
- **The helper** runs as root. Every ten seconds it reads the lid, the charger, the battery, the network and the heat,
  then turns the switch on or off. That same switch blocks macOS's own emergency sleep, so the helper gives it back when
  the Mac heats up.

If the app crashes under a closed lid, the work goes on until the lid opens. If the helper is stopped, for example in
System Settings, it gives sleep back first. Insomnowl connects to nothing and collects
nothing. `/var/log/insomnowl.log` says when the switch changed and why.

To read what runs with your password before you give it:

```sh
/Volumes/Insomnowl/Insomnowl.app/Contents/MacOS/Insomnowl --install-command
```

## Remove it

Quit it from the menu, then move it from Applications to the Trash. Its helper notices within two minutes, gives sleep
back to macOS and deletes itself.

## Build it

With Xcode installed:

```sh
swift test
```

```sh
scripts/build.sh
```

The second one writes `dist/Insomnowl.dmg`. On GitHub, the `Build and install` workflow then installs that file on three
clean Macs, macOS 27 and 26 on Apple silicon and macOS 15 on Intel, pauses it, kills it, repairs it, updates it and deletes it
(`Tests/clean-mac.sh`). A pushed tag such as `v1.0.0` publishes the installer in the releases.

| Folder | What is in it |
| :-- | :-- |
| `Sources/Core` | the rules, the readings of the Mac, the install command: everything the tests cover |
| `Sources/Helper` | the part that runs as root |
| `Sources/Insomnowl` | the owl, its menu and its window |
| `Resources` | the icon, the installer's window and its background; `swift run Insomnowl --render <folder>` draws the pictures again |

[MIT license](LICENSE)
