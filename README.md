<img src="docs/banner.jpg" alt="Insomnowl, an owl standing on a closed MacBook. Close the lid, your Mac keeps working: on the charger, on battery, no external screen.">

# Insomnowl

**Keep your MacBook awake with its lid closed, on the charger or on battery.** No external screen, no keyboard, no charger needed.

**[⬇ Download Insomnowl](https://github.com/houssemzaier/insomnowl/releases/latest/download/Insomnowl.dmg)** · macOS 13 or later, Apple silicon and Intel · free, open source · [En français](#en-français)

A MacBook falls asleep a few seconds after its lid closes, and everything it was doing stops. Insomnowl is a small owl in the menu bar, near the clock, that keeps it awake:

- the coding agent you follow from your phone goes on,
- the long build, download, upload or render finishes,
- the SSH session stays connected.

| <img src="docs/menu-awake.png" width="308" alt="The owl's menu, eyes open: Awake, even with the lid closed"> | <img src="docs/menu-paused.png" width="308" alt="The owl's menu, eyes closed: Paused, this Mac sleeps as usual"> |
| :-: | :-: |
| **Eyes open:** the Mac stays awake | **Eyes closed:** it sleeps as usual |

## Install

<img src="docs/installer.png" width="730" alt="The installer: double-click the owl, or drag it onto Applications">

1. Open `Insomnowl.dmg` and double-click the owl.
2. Click **Install**, then type your Mac's password. macOS asks for it in its own window, once: the app never sees it.
3. Close the lid.

> [!NOTE]
> **macOS stops it the first time**, because the app has no paid Apple signature. Click **Done**, not Move to Trash. Then open System Settings > Privacy & Security and click **Open Anyway**. On macOS 27 the password window gives the same warning, and its button is **Allow Access**.

## Before the Mac goes into a bag

> [!WARNING]
> **Pause the owl first.** A Mac that works gets warm, and a bag keeps the heat in.

On battery, Insomnowl also lets go by itself, for the day you forget:

| | It lets the Mac sleep |
| :-- | :-- |
| On the charger | never, unless the Mac gets very hot |
| On battery | at 30 %, after 5 minutes without a network, or as soon as it heats up |
| Paused or quit | whenever macOS wants, as before |

Outside, the Mac loses the Wi-Fi and falls asleep after five minutes. With a phone hotspot in the same bag it does not: the network never goes away. Once asleep on battery with its lid closed, it stays asleep until the lid opens or the charger comes back.

## Questions

**Does the screen stay on under the lid?** No, Insomnowl turns it off. It never touches an external screen.

**Does it come back after a restart?** Yes, it opens at login. With a disk encrypted by FileVault, nothing runs before you type your password.

**Where is the owl?** An app in full screen hides the whole menu bar: move the pointer to the top of the screen.

**The menu says that its helper does not answer.** Open System Settings > General > Login Items & Extensions, allow Insomnowl in the background, then choose **Repair…** in the menu.

**What does it send?** Nothing. It opens no connection and collects nothing. `/var/log/insomnowl.log` says when it kept the Mac awake or let it sleep, and why.

**What runs with my password?** A small helper, because only root can turn the switch. To read the exact commands before you say yes:

```sh
/Volumes/Insomnowl/Insomnowl.app/Contents/MacOS/Insomnowl --install-command
```

**How do I remove it?** Quit it from the menu, then move it from Applications to the Trash. Its helper notices within two minutes, gives sleep back to macOS and deletes itself.

**Something is wrong, or you have an idea?** [Open an issue](https://github.com/houssemzaier/insomnowl/issues), in English or in French.

## How it works

`caffeinate` and most apps of this kind stop a Mac from sleeping when nobody uses it, but a closed lid ignores them. The kernel has one switch that refuses every sleep, and only root can turn it. So there are two parts:

- **The app** shows the owl and tells the helper what you want, through a Darwin notification.
- **The helper** runs as root. Every ten seconds it reads the lid, the charger, the battery, the network and the heat, then turns the switch on or off.

If the app crashes under a closed lid, the work goes on until the lid opens. If the helper is stopped, it gives sleep back first.

It was measured on a MacBook Pro M2 with macOS 27.2, unplugged, its lid closed for 36 minutes: no sleep in macOS's own log, and the network answered 425 times out of 425. It also came back by itself after a restart.

### What a closed lid really does

Notes for whoever builds something similar.

- **`pmset disablesleep 1` holds.** It sets `SleepDisabled`, the first thing the kernel checks before any sleep. Apple's manual does not mention it, it needs root, and it survives a restart.
- **It refuses macOS's emergency sleep too.** Whoever turns it on has to watch the heat and the battery, and give it back.
- **Turning it off is not enough.** The kernel does not look again at a lid that is already closed: ask for `pmset sleepnow`, and ask again until the Mac has really slept.
- **Give it back when you start, not only when you stop.** During a shutdown `pmset` can no longer write, so the switch is still on at the next start.
- **The lid switch that needs no password does not hold.** `kPMSetClamshellSleepState`, from Apple's public headers, keeps a closed Mac awake until something lights the screen. `powerd` then writes its own value over it, and the Mac sleeps at once.
- **On the charger, the screen can light under the lid,** for anything that looks like a user, such as an app that moves the mouse. `CGDisplayIsAsleep` sees it, `pmset displaysleepnow` turns it off.
- **Did it really stay awake?** Ask the kernel, not your own log: `sysctl kern.sleeptime kern.waketime`, and `pmset -g log` for the details.

## Build it

With Xcode installed, `swift test` runs the tests and `scripts/build.sh` writes `dist/Insomnowl.dmg`.

On GitHub, the `Build and install` workflow then installs that file on three clean Macs, macOS 27 and 26 on Apple silicon and macOS 15 on Intel. It pauses it, kills it, repairs it, updates it and deletes it (`Tests/clean-mac.sh`). A pushed tag such as `v1.0.2` publishes the installer in the [releases](https://github.com/houssemzaier/insomnowl/releases).

| Folder | What is in it |
| :-- | :-- |
| `Sources/Core` | the rules, the readings of the Mac, the install command: everything the tests cover |
| `Sources/Helper` | the part that runs as root |
| `Sources/Insomnowl` | the owl, its menu and its window |
| `Resources` | the icon, the installer's window and its background; `swift run Insomnowl --render <folder>` draws the pictures again |

## En français

**Insomnowl garde votre MacBook éveillé capot fermé, sur secteur ou sur batterie.** Pas besoin d'écran externe, de clavier ni de chargeur. L'application parle français et anglais.

1. [Téléchargez Insomnowl](https://github.com/houssemzaier/insomnowl/releases/latest/download/Insomnowl.dmg), ouvrez le fichier et double-cliquez sur le hibou.
2. macOS le bloque la première fois. Cliquez sur **Terminé**, puis ouvrez Réglages Système > Confidentialité et sécurité et cliquez sur **Ouvrir quand même**.
3. Cliquez sur **Installer**, tapez le mot de passe de votre Mac, puis fermez le capot.

Le hibou est en haut de l'écran, près de l'heure. Ses yeux sont ouverts quand le Mac reste éveillé. Cliquez dessus pour le mettre en pause ou le quitter.

**Mettez-le en pause avant de ranger le Mac dans un sac :** un Mac qui travaille chauffe. Sur batterie, il laisse aussi le Mac dormir à 30 %, après 5 minutes sans réseau, ou dès qu'il chauffe.

## License

[MIT](LICENSE): use it, change it, share it.
