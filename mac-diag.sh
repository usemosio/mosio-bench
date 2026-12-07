#!/usr/bin/env bash
# macOS diagnosis: is the canvas path slow because macOS throttles the render (App Nap, Low Power Mode, battery,
# heat) or because of the encoder itself? Runs the GPU set twice, normally and under `caffeinate`, and records the
# power state. Send back the zip it prints. Takes about 7 minutes.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HOME/mosio-diag}; rm -rf "$OUT"; mkdir -p "$OUT"
{
  echo "== machine"; sysctl -n machdep.cpu.brand_string hw.memsize hw.ncpu; sw_vers
  echo "== mosio"; mosio --version
  echo "== power"; pmset -g batt; pmset -g | grep -iE 'lowpowermode|powermode' ; pmset -g therm
  echo "== load"; uptime
} > "$OUT/info.txt" 2>&1
cat "$OUT/info.txt"
echo; echo "== A: normal"
BENCH_SET=gpu MOSIO_BENCH_NO_CANARY=1 "$HERE/run.sh" "$OUT/a" | tail -6
echo; echo "== B: under caffeinate (macOS may not throttle)"
caffeinate -dimsu env BENCH_SET=gpu MOSIO_BENCH_NO_CANARY=1 "$HERE/run.sh" "$OUT/b" | tail -6
echo; echo "== C: deeper encoder queue (8 frames) + realtime latency mode, under caffeinate"
caffeinate -dimsu env BENCH_SET=gpu-fast MOSIO_CANVAS_QUEUE=8 MOSIO_CANVAS_LATENCY=realtime MOSIO_BENCH_NO_CANARY=1 "$HERE/run.sh" "$OUT/c" | tail -3
{ echo "== power after"; pmset -g batt; pmset -g therm; } >> "$OUT/info.txt" 2>&1
rm -f "$OUT"/{a,b,c}/out/*.mp4 2>/dev/null
( cd "$(dirname "$OUT")" && zip -qr "$OUT.zip" "$(basename "$OUT")" -x '*/sw/*' '*/gpu/*' )
echo; echo "Send this file back: $OUT.zip"
