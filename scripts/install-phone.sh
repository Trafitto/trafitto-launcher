#!/bin/sh
# Install a Trafitto Launcher APK on a connected phone and get it compiled right away.
#
# A sideloaded APK starts uncompiled (interpreter + JIT). Android only compiles it in a nightly
# job that needs the phone charging and idle, and on a OnePlus Nord that job skipped the launcher
# for 7 nights (1.6.2 ran uncompiled from 26 Nov to 3 Dec). So: install, use the launcher for a
# bit so ART records which code runs, compile with that profile, check it, restart the launcher
# (a running process keeps its old code until it restarts).
#
# The phone must be unlocked and not in use: the warm-up drives the screen for about a minute.
# usage: scripts/install-phone.sh path/to/app.apk [adb serial]
set -e

APK=$1
[ -n "$APK" ] || { echo "usage: $0 path/to/app.apk [adb serial]" >&2; exit 2; }
[ -n "$2" ] && export ANDROID_SERIAL=$2
PKG=it.trafitto.launcher

# Screen size, for swipes that work on any phone
SIZE=$(adb shell wm size | tail -1 | sed 's/.*: //')
W=${SIZE%x*}
H=${SIZE#*x}
x() { echo $(($1 * W / 100)); }
y() { echo $(($1 * H / 100)); }

warm_up() {
  adb shell input keyevent KEYCODE_HOME; sleep 3
  # Return to home a few times
  for i in 1 2 3; do
    adb shell am start -W -n com.android.settings/.Settings >/dev/null; sleep 2
    adb shell input keyevent KEYCODE_HOME; sleep 2
  done
  # Search and the app list
  adb shell input swipe "$(x 50)" "$(y 83)" "$(x 50)" "$(y 38)" 250; sleep 2
  adb shell input keyevent KEYCODE_BACK; sleep 1
  for i in 1 2 3 4 5 6 7 8; do adb shell input swipe "$(x 50)" "$(y 75)" "$(x 50)" "$(y 21)" 150; sleep 0.3; done
  adb shell input keyevent KEYCODE_HOME; sleep 2
  # Calendar
  adb shell input swipe "$(x 14)" "$(y 50)" "$(x 88)" "$(y 50)" 200; sleep 2
  for i in 1 2 3; do adb shell input swipe "$(x 50)" "$(y 71)" "$(x 50)" "$(y 25)" 150; sleep 0.5; done
  adb shell input keyevent KEYCODE_HOME; sleep 5
}

status() {
  adb shell dumpsys package dexopt | awk -v p="[$PKG]" '$1 == p { f = 1 } f && /status=/ { print; exit }'
}

adb install -r "$APK"
for try in 1 2 3; do
  warm_up
  adb shell cmd package bg-dexopt-job "$PKG" >/dev/null
  case "$(status)" in
    *status=speed*)
      adb shell am force-stop "$PKG"
      adb shell input keyevent KEYCODE_HOME
      echo "Installed and compiled:$(status)"
      exit 0 ;;
  esac
  echo "Not compiled yet ($(status | sed 's/^ *//')), warming up again ($try/3)"
done
echo "ERROR: $PKG is still not compiled:$(status)" >&2
exit 1
