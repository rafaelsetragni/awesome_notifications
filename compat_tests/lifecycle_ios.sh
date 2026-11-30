#!/bin/bash
# displayOnForeground / displayOnBackground in every app lifecycle (iOS simulator).
#   ./lifecycle_ios.sh app_v012|app_v1 <simulator udid>
#   (after: flutter build ios --simulator --debug -t lib/lifecycle_main.dart)
APP=$1; U=$2; DIR=$(cd "$(dirname "$0")/$APP" && pwd)
export SIMCTL_CHILD_TZ=America/Sao_Paulo
B=$(grep -m1 'PRODUCT_BUNDLE_IDENTIFIER = ' "$DIR/ios/Runner.xcodeproj/project.pbxproj" | sed 's/.*= //; s/;//')
api() { curl -s -m 8 "http://127.0.0.1:8765/$1"; }
launch() { xcrun simctl launch $U $B >/dev/null; for _ in $(seq 1 60); do api lifecycle | grep -qE "ground|error" && break; sleep 0.5; done; sleep 1; }
away() { xcrun simctl launch $U com.apple.Preferences >/dev/null; }
create() { local i=0; for fb in "1 1" "1 0" "0 1" "0 0"; do i=$((i+1)); read -r f b <<<"$fb"
  local r; r=$(api "create?id=$(( $1*10+i ))&fg=$f&bg=$b${2:+&in=$2}"); [ "$r" = true ] || echo "   create $(( $1*10+i )) -> $r"; done; }
NAMES=(x fg+bg fg bg none)
report() { local ids out=""; ids=" $(api delivered | tr -d '[]"' | tr ',' ' ') "
  for i in 1 2 3 4; do case $ids in *" $(( $1*10+i )) "*) out="$out ${NAMES[$i]}=shown";; *) out="$out ${NAMES[$i]}=-";; esac; done; echo "$2:$out"; }
evs() { echo "   events: $(api events | tr -d '[]"' | tr ',' '\n' | grep -E " $1[1-4] " | sort | tr '\n' ';')"; }
done_() { sleep 5; evs $1; api reset >/dev/null; sleep 1; }
for p in $(xcrun simctl listapps $U | grep -oE 'me\.carda\.compat[A-Za-z0-9._-]*' | sort -u); do xcrun simctl terminate $U $p 2>/dev/null; done
xcrun simctl uninstall $U $B 2>/dev/null; xcrun simctl install $U "$DIR/build/ios/iphonesimulator/Runner.app" || exit 1
applesimutils --byId $U --bundle $B --setPermissions notifications=YES >/dev/null 2>&1; sleep 8
launch; api reset >/dev/null
echo "# foreground: allowed $(api allowed)"
create 1; sleep 3; report 1 "foreground, immediate"; done_ 1
create 2 6; sleep 12; report 2 "foreground, scheduled"; done_ 2
api hold >/dev/null; away; sleep 5; echo "# lifecycle out of the foreground: $(api lifecycle)"
create 4; sleep 3; report 4 "background, immediate (still in background)"; launch; report 4 "background, immediate"; done_ 4
create 5 8; away; sleep 14; launch; report 5 "background, scheduled"; done_ 5
create 9 8; sleep 1; xcrun simctl terminate $U $B; sleep 14; launch; report 9 "terminated, scheduled"; done_ 9
create 10 14; sleep 1; xcrun simctl terminate $U $B; sleep 1; xcrun simctl launch $U $B >/dev/null; sleep 20; report 10 "reopened before it fires, scheduled"; done_ 10
xcrun simctl terminate $U $B
