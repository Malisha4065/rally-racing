#!/usr/bin/env bash
# Joins pictures into one sheet. Usage: tests/sheet.sh <out.png> <columns> <width each> <pictures...>
out="$1"; cols="$2"; w="$3"; shift 3
n=$#; inputs=(); chain=""; i=0; layout=""
h=$((w * 9 / 16))
for f in "$@"; do inputs+=(-i "$f"); chain+="[$i]scale=$w:$h[p$i];"; layout+="$((i % cols * w))_$((i / cols * h))|"; i=$((i + 1)); done
for ((k = 0; k < n; k++)); do chain+="[p$k]"; done
ffmpeg -v error -y "${inputs[@]}" -filter_complex "${chain}xstack=inputs=$n:layout=${layout%|}:fill=black" -frames:v 1 "$out"
