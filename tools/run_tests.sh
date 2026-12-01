#!/bin/bash
# Runs the game's test suites headless and fails if any suite doesn't print PASS.
# usage: tools/run_tests.sh [path/to/godot]   (CI passes ~/godot/godot)
# Each suite boots the real island (lab4.tscn) with a test flag and quits by itself.
GODOT=${1:-godot}
cd "$(dirname "$0")/.."
DATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Tidewater"
# (--paneltest, --naturetest and --harbortest need a real renderer for their taps; they run
#  locally under a virtual screen, not here)
SUITES=${SUITES:-"--factorytest --econtest --openingtest --powertest --placetest --belttest --uitest
--gesturetest --drawertest --settingstest --updatetest --skytest --edgetest
--junctiontest --undotest --overviewtest --foundrytest --soundtest --ordertest --powerruletest --savetest=1 --savetest=2 --savetest=3 --savetest=4 --savetest=5 --savetest=6 --savetest=7"}
fails=0
for t in $SUITES; do
	rm -f "$DATA/boot_state.txt"
	out=$(timeout 300 "$GODOT" --headless --path . -- "$t" 2>&1)
	line=$(echo "$out" | grep -E "^[A-Z0-9]+TEST[0-9]? " | tail -1)
	errs=$(echo "$out" | grep -c "SCRIPT ERROR")
	if echo "$line" | grep -q "PASS$" && [ "$errs" = "0" ]; then
		echo "ok   $t"
	else
		echo "FAIL $t (script errors: $errs)"
		echo "$line" | grep -oE '"[a-z_0-9]+": false' | sed 's/^/     /'
		echo "$out" | grep "SCRIPT ERROR" | head -3 | sed 's/^/     /'
		fails=$((fails + 1))
	fi
done
echo "$fails suite(s) failed"
[ "$fails" = "0" ]
