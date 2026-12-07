#!/bin/bash
# displayOnForeground / displayOnBackground in every app lifecycle (Android).
#   ./lifecycle_android.sh app_v012|app_v1 <device>    (after: flutter build apk --debug -t lib/lifecycle_main.dart)
# Prints, per scenario, the combinations shown by the system and the events
# received: run it on both apps and diff the outputs.
export PATH="$HOME/Library/Android/sdk/platform-tools:$PATH"
APP=$1; A="adb -s $2"; DIR=$(cd "$(dirname "$0")/$APP" && pwd)
PK=me.carda.compat.$(grep '^name:' "$DIR/pubspec.yaml" | awk '{print $2}')
api() { curl -s -m 8 "http://127.0.0.1:8765/$1"; }
launch() { $A shell am start -n $PK/.MainActivity >/dev/null 2>&1; for _ in $(seq 1 40); do api lifecycle | grep -q ground && break; sleep 0.5; done; sleep 1; }
shown() { $A shell dumpsys notification --noredact | sed '/Notification List/,/^  [A-Z]/!d' | grep -oE "pkg=$PK user=[^ ]+ id=-?[0-9]+" | grep -oE "id=-?[0-9]+" | cut -d= -f2 | sort -un | tr '\n' ' '; }
# id = scenario*10 + 1..4: 1 fg+bg  2 fg only  3 bg only  4 none
create() { # scenario [seconds]
  local i=0; for fb in "1 1" "1 0" "0 1" "0 0"; do i=$((i+1)); set -- "$1" "$2"; read -r f b <<<"$fb"
    local r; r=$(api "create?id=$(( $1*10+i ))&fg=$f&bg=$b${2:+&in=$2}"); [ "$r" = true ] || echo "   create $(( $1*10+i )) -> $r"; done; }
report() { # scenario label
  local ids out=""; ids=" $(shown) "
  for i in 1 2 3 4; do case $ids in *" $(( $1*10+i )) "*) out="$out ${NAMES[$i]}=shown";; *) out="$out ${NAMES[$i]}=-";; esac; done
  echo "$2:$out"; }
NAMES=(x fg+bg fg bg none)
evs() { echo "   events: $(api events | tr -d '[]"' | tr ',' '\n' | grep -E " $1[1-4] " | sort | tr '\n' ';')"; }
clean() { $A shell cmd notification cancel_all >/dev/null 2>&1; $A shell service call notification 1 >/dev/null 2>&1; api reset >/dev/null; }

# The other app would answer on the same port.
for p in awn_compat_v012 awn_compat_v1; do $A shell am force-stop me.carda.compat.$p; done
$A uninstall $PK >/dev/null 2>&1; $A install -r "$DIR/build/app/outputs/flutter-apk/app-debug.apk" | tail -1
$A shell pm grant $PK android.permission.POST_NOTIFICATIONS; $A shell appops set $PK SCHEDULE_EXACT_ALARM allow
$A shell dumpsys deviceidle whitelist +$PK >/dev/null
$A forward tcp:8765 tcp:8765 >/dev/null; $A shell input keyevent WAKEUP; $A shell wm dismiss-keyguard; launch

echo "# lifecycle foreground: $(api lifecycle)"
api reset >/dev/null; create 1; sleep 3; report 1 "foreground, immediate"; evs 1; api reset >/dev/null
create 2 5; sleep 12; report 2 "foreground, scheduled"; evs 2; api reset >/dev/null
$A shell cmd statusbar expand-notifications; sleep 2; create 3; sleep 3; report 3 "foreground under the shade, immediate"; evs 3; $A shell cmd statusbar collapse; sleep 1; api reset >/dev/null
$A shell input keyevent HOME; sleep 3; echo "# lifecycle background: $(api lifecycle)"
create 4; sleep 3; report 4 "background, immediate"; evs 4; launch; api reset >/dev/null
create 5 8; $A shell input keyevent HOME; sleep 15; report 5 "background, scheduled"; launch; evs 5; api reset >/dev/null
$A shell input keyevent SLEEP; sleep 3; echo "# lifecycle screen off: $(api lifecycle)"
create 6; sleep 3; report 6 "screen off, immediate"; $A shell input keyevent WAKEUP; $A shell wm dismiss-keyguard; sleep 2; evs 6; api reset >/dev/null
create 7 8; $A shell input keyevent SLEEP; sleep 15; report 7 "screen off, scheduled"; $A shell input keyevent WAKEUP; $A shell wm dismiss-keyguard; sleep 2; evs 7; api reset >/dev/null
create 8 10; api finish >/dev/null; sleep 16; echo "# process after finish: $($A shell pidof $PK >/dev/null && echo alive || echo dead)"
report 8 "activity finished, scheduled"; launch; sleep 3; evs 8; api reset >/dev/null
create 9 12; $A shell input keyevent HOME; sleep 2; $A shell am kill $PK; sleep 1; $A shell "run-as $PK kill -9 \$(pidof $PK)" 2>/dev/null; echo "# process killed: $($A shell pidof $PK >/dev/null && echo alive || echo dead)"
sleep 18; report 9 "terminated, scheduled"; launch; sleep 4; evs 9; api reset >/dev/null
create 10 14; $A shell input keyevent HOME; sleep 2; $A shell "run-as $PK kill -9 \$(pidof $PK)" 2>/dev/null; sleep 1; $A shell am start -n $PK/.MainActivity >/dev/null 2>&1; sleep 18; report 10 "reopened before it fires, scheduled"; evs 10; api reset >/dev/null
$A forward --remove tcp:8765 >/dev/null
