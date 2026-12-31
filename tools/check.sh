#!/bin/bash
# Проверки одной командой. tools/check.sh: быстрый набор (герои, около 30 с), после каждой правки.
# tools/check.sh full: всё вместе с большими битвами и касаниями, перед сборкой. Итог последней строкой, код ошибки 1 при провале.
cd "$(dirname "$0")/.." || exit 2
OUT=/tmp/tide_check; rm -rf "$OUT"; mkdir -p "$OUT"
t() { local n=$1; shift; timeout 560 godot --headless --path . --script "$@" >"$OUT/$n.log" 2>&1; echo $? >"$OUT/$n.code"; }
w() { XDG_DATA_HOME=$OUT/xdg_$1 timeout 400 xvfb-run -a -s "-screen 0 1560x720x24" godot --path . --audio-driver Dummy --resolution 1560x720 -- "$1" >"$OUT/$1.log" 2>&1; echo $? >"$OUT/$1.code"; }
[ -d .godot ] || godot --headless --path . --import >"$OUT/import.log" 2>&1
(t parse tests/parse_all.gd; t arch tests/arch_test.gd; t print0 tests/print_test.gd -- 0 4) &
(t hero tests/hero_test.gd; t lab tests/lab_test.gd; t walk tests/walk_test.gd; t away tests/away_test.gd; t life tests/life_sim.gd -- check; t print1 tests/print_test.gd -- 1 4) &
(t print2 tests/print_test.gd -- 2 4; t heed tests/mind_test.gd -- heed save) &
(t print3 tests/print_test.gd -- 3 4; t traits tests/mind_test.gd -- fear care; t flex tests/flex_test.gd; t stuck tests/stuck_test.gd -- 1 12) &
wait
if [ "$1" = full ]; then
	(t arena tests/arena_test.gd; t camp1 tests/camp_test.gd -- 1 12; t run tests/run_tests.gd; t battle tests/battle_tests.gd; t enemy tests/enemy_test.gd; t tiers tests/tiers_test.gd) &
	(t camp2 tests/camp_test.gd -- 2 12; t intent1 tests/intent_test.gd -- island_01; t flee tests/flee_test.gd -- island_01 isle_06; t sand tests/sand_test.gd -- 3 isle_04 isle_16) &
	(t horde tests/horde_test.gd -- isle_16 new_5; t intent2 tests/intent_test.gd -- isle_07; t swirl tests/swirl_test.gd -- isle_02 isle_16 isle_23; t cliff tests/cliff_test.gd -- 3 island_01 isle_09) &
	(t march tests/march_test.gd -- 1 28; t stand tests/stand_test.gd -- island_01 isle_23 isle_16 isle_09; t tangle tests/tangle_test.gd -- island_01 isle_16) &
	wait
	(w flow; w heroes) & (w fits; w away; w lab) & wait
fi
bad=0
for f in "$OUT"/*.code; do
	n=$(basename "$f" .code); l="$OUT/$n.log"
	e=$(grep -m5 "FAIL\|SCRIPT ERROR\|Parse Error\|Провалено [1-9]" "$l")
	c=$(cat "$f")
	if [ -n "$e" ] || [ "$c" != 0 ]; then bad=$((bad + 1)); echo "ПЛОХО $n (код $c): $e"; fi
done
echo "ИТОГ: наборов $(ls "$OUT"/*.code | wc -l), с провалами $bad. Журналы: $OUT"
[ $bad = 0 ]
