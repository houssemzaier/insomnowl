#!/bin/bash
# Installs Insomnowl for real on a Mac that never saw it, the way a person does, and checks that it keeps that Mac awake,
# that quitting gives sleep back, and that deleting it leaves nothing.
#   Tests/clean-mac.sh <Insomnowl.dmg> <folder for the pictures>
# Only for GitHub's throwaway Macs: it lets every administrator request through, where a person types the password.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "This changes the security of the Mac it runs on: GitHub's Macs only."; exit 1; }
dmg=$1 pictures=$2
app=/Applications/Insomnowl.app
helper=io.github.houssemzaier.insomnowl.helper
mkdir -p "$pictures"
failures=0

check() { # check <seconds it may take> <what must be true> <command>
  local start=$SECONDS
  until eval "$3" > /dev/null 2>&1; do
    if [ $((SECONDS - start)) -ge "$1" ]; then echo "WRONG  $2"; failures=$((failures + 1)); return 1; fi
    sleep 0.5
  done
  echo "right  $2 ($((SECONDS - start)) s)"
}
must() { check "$@" || { picture stopped-here; echo "== stopped: the rest depends on it"; exit 1; }; }
awake="pmset -g | grep -qE 'SleepDisabled[[:space:]]+1'"
asleep_allowed="! $awake"
picture() { screencapture -x "$pictures/$1.png" 2>&1 | head -2; }
from=/Volumes/Insomnowl/Insomnowl.app # the app that ui, press and menu talk to: during an update, two of them run
ui() { osascript -e "tell application \"System Events\" to tell (first process whose unix id is $(pgrep -f "^$from/")) to $1" 2>&1; }
press() { # the blue button of the window, by its key
  ui 'set frontmost to true'
  osascript -e 'tell application "System Events" to key code 36' 2>&1
}
menu() { # menu <picture> [<item to click>]: opens the owl's menu, takes a picture, clicks the item or closes the menu
  (ui 'click menu bar item 1 of menu bar 1' > /dev/null &)
  sleep 2
  picture "$1"
  if [ $# = 2 ]; then ui "click menu item \"$2\" of menu 1 of menu bar item 1 of menu bar 1" > /dev/null
  else osascript -e 'tell application "System Events" to key code 53'; fi
  sleep 1
}

sw_vers | tr '\n' ' '; uname -m
echo "== the installer"
hdiutil attach -quiet "$dmg"
open /Volumes/Insomnowl; sleep 3; picture 1-installer
check 5 "the app in the installer has an intact signature" "codesign --verify --deep --strict /Volumes/Insomnowl/Insomnowl.app"
must 1 "this Mac may sleep before" "$asleep_allowed"

echo "== double-click on the owl, then Install"
sudo security authorizationdb read system.privilege.admin > /tmp/admin-right.plist 2> /dev/null
sudo security authorizationdb write system.privilege.admin allow 2> /dev/null
open $from
check 10 "its window opens" "ui 'get name of window 1' | grep -q Insomnowl"
sleep 1; picture 2-install
press
must 15 "the app is in Applications" "[ -d $app ]"
must 20 "the copy runs" "pgrep -f ^$app/Contents/MacOS/Insomnowl"
must 20 "the helper runs, as root" "ps -axo user,command | grep -q '^root .*$helper'"
must 5 "the Mac stays awake" "$awake"
sleep 2; picture 3-installed
from=$app
press

echo "== the owl near the clock"
menu 4-menu
menu 5-menu "Keep Working with the Lid Closed"
check 5 "paused: the Mac may sleep" "$asleep_allowed"
menu 6-paused "Keep Working with the Lid Closed"
check 5 "on again: awake" "$awake"
opens_at_login="sudo sfltool dumpbtm | grep -A12 'Name: Insomnowl' | grep -q 'enabled, allowed'"
check 5 "it opens at login" "$opens_at_login"

echo "== quit, crash, restart of the helper"
menu 7-quit "Quit Insomnowl"
check 5 "quit from the menu: the Mac may sleep" "$asleep_allowed"
check 5 "and the owl is gone" "! pgrep -f ^$app/Contents/MacOS/Insomnowl"
open $app; check 5 "opened again: awake" "$awake"
killall Insomnowl; check 5 "ended from a terminal: the Mac may sleep" "$asleep_allowed"
open $app; check 5 "opened again: awake" "$awake"
killall -9 Insomnowl; check 15 "killed with the lid open: the Mac may sleep" "$asleep_allowed"
open $app; check 5 "opened again: awake" "$awake"
sudo launchctl kickstart -k system/$helper; sleep 2; check 5 "the helper restarts and remembers" "$awake"

echo "== the helper is stopped for good, as when it is switched off in System Settings"
sudo launchctl bootout system/$helper
check 5 "the Mac may sleep" "$asleep_allowed"
for delay in 0 0.02 0.05 0.1 0.2; do # stopped again while it turns the switch on
  sudo launchctl bootstrap system /Library/LaunchDaemons/$helper.plist; sleep $delay; sudo launchctl bootout system/$helper
done
sleep 1; check 1 "started and stopped at once, five times: the Mac may sleep" "$asleep_allowed"
menu 8-repair "Repair…"
check 20 "repaired from the menu: awake" "$awake"
press

echo "== install again over it, as for an update"
from=/Volumes/Insomnowl/Insomnowl.app
open -n $from
check 10 "the installer's window opens" "ui 'get name of window 1' | grep -q Insomnowl"
sleep 1
allowed=$(grep -c "may sleep" /var/log/insomnowl.log)
notifyutil -p io.github.houssemzaier.insomnowl.request # the helper looks now, and not again for ten seconds
press
check 15 "the older one is in the Trash" "ls ~/.Trash | grep -q Insomnowl"
check 15 "the new one runs" "pgrep -f ^$app/Contents/MacOS/Insomnowl"
check 10 "and the Mac stays awake" "$awake"
check 1 "without a moment when it may sleep" "[ \$(grep -c 'may sleep' /var/log/insomnowl.log) = $allowed ]"
check 1 "it still opens at login" "$opens_at_login"
picture 9-updated

echo "== the log"; cat /var/log/insomnowl.log

echo "== delete it"
killall Insomnowl; rm -rf $app
check 90 "the helper removed itself" "[ ! -e /Library/LaunchDaemons/$helper.plist ] && [ ! -e /Library/PrivilegedHelperTools/$helper ]"
check 5 "nothing runs any more" "! launchctl print system/$helper"
check 5 "the Mac may sleep" "$asleep_allowed"

echo "== a copy downloaded by a browser, after Open Anyway, and macOS's own password window"
sudo security authorizationdb write system.privilege.admin < /tmp/admin-right.plist 2> /dev/null
download=~/Downloads/Insomnowl.app marked="xattr -r"
cp -R $from $download
find $download -exec xattr -w com.apple.quarantine "00c3;$(printf %x "$(date +%s)");Safari;" {} +
check 1 "the download has its mark" "$marked $download | grep -q quarantine"
from="/private/var/folders/.*/Insomnowl.app" # where macOS runs a download from
(open $download &)
check 10 "its window opens" "ui 'get name of window 1' | grep -q Insomnowl"
sleep 1; press
check 15 "the copy in Applications runs, without the mark" "pgrep -f ^$app/Contents/MacOS/Insomnowl && ! $marked $app | grep -q quarantine"
sleep 6; picture 10-password
check 1 "nothing is installed without the password" "[ ! -e /Library/LaunchDaemons/$helper.plist ]"

echo "== $failures wrong"
exit $((failures > 0))
