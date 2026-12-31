#!/bin/bash
# Вылазки без окна на четырёх ядрах: tools/sim.sh ЧИСЛО [level=3 grow=2 wits=150 foe=120]. Итог: победы, выжившие, желания героев.
cd "$(dirname "$0")/.." || exit 2
N=$(( (${1:-32} + 3) / 4 ))
for i in 0 1 2 3; do timeout 300 godot --headless --path . --script tests/sortie_sim.gd -- $N from=$((i * N)) "${@:2}" >/tmp/tide_sim_$i.log 2>&1 & done; wait
grep -h "SCRIPT ERROR" /tmp/tide_sim_?.log | sort | uniq -c | head -3
grep -h "ЖЕЛАНИЯ" /tmp/tide_sim_0.log
awk '/^СУММА/{n+=$2;w+=$3;a+=$4;k+=$5} END{printf "вылазок %d, побед %.0f%%, выживает %.2f из 5, убито %.1f\n",n,100*w/n,a/n,k/n}' /tmp/tide_sim_?.log
