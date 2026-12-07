#!/bin/bash
# displayOnForeground / displayOnBackground in every app lifecycle (macOS, 1.0.0 only: it follows iOS).
#   FLUTTER_XCODE_CODE_SIGN_IDENTITY=- FLUTTER_XCODE_CODE_SIGN_STYLE=Manual flutter build macos --debug -t lib/lifecycle_main.dart
APPDIR="$(cd "$(dirname "$0")/app_v1" && pwd)/build/macos/Build/Products/Debug/awn_compat_v1.app"
api() { curl -s -m 8 "http://127.0.0.1:8765/$1"; }
launch() { open "$APPDIR"; for _ in $(seq 1 40); do api lifecycle | grep -q ground && break; sleep 0.5; done; sleep 2; }
quit() { pkill -x awn_compat_v1; sleep 1; }
create() { local i=0; for fb in "1 1" "1 0" "0 1" "0 0"; do i=$((i+1)); read -r f b <<<"$fb"
  local r; r=$(api "create?id=$(( $1*10+i ))&fg=$f&bg=$b${2:+&in=$2}"); [ "$r" = true ] || echo "   create $(( $1*10+i )) -> $r"; done; }
NAMES=(x fg+bg fg bg none)
report() { local ids out=""; ids=" $(api delivered | tr -d '[]"' | tr ',' ' ') "
  for i in 1 2 3 4; do case $ids in *" $(( $1*10+i )) "*) out="$out ${NAMES[$i]}=shown";; *) out="$out ${NAMES[$i]}=-";; esac; done; echo "$2 ($(api lifecycle | tr -d '"')):$out"; }
done_() { api show >/dev/null; sleep 4; echo "   events: $(api events | tr -d '[]"' | tr ',' '\n' | grep -E " $1[1-4] " | sort | tr '\n' ';')"; api reset >/dev/null; sleep 1; }
quit; launch; api show >/dev/null; sleep 1; api reset >/dev/null; echo "allowed $(api allowed)"
api show >/dev/null; create 1; sleep 3; report 1 "active, immediate"; done_ 1
create 2 6; for _ in $(seq 1 10); do api show >/dev/null; sleep 1; done; report 2 "active, scheduled"; done_ 2
open -a Finder; sleep 2; create 3; sleep 3; report 3 "inactive, immediate"; done_ 3
create 4 8; open -a Finder; sleep 14; report 4 "inactive, scheduled"; done_ 4
api hold >/dev/null; sleep 2; create 5; sleep 3; report 5 "hidden, immediate"; done_ 5
create 6 8; api hold >/dev/null; sleep 14; report 6 "hidden, scheduled"; done_ 6
create 7 8; sleep 1; quit; sleep 14; launch; report 7 "terminated, scheduled"; done_ 7
quit
