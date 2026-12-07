#!/usr/bin/env bash
# Render speed on one machine: the same 1080x1920, 300-frame scene (kinetic type, shapes, a photo, a three.js cube) at
# --quality master (png) and fast (canvas direct), on the CPU (SwiftShader) and the GPU profile, with the in-page
# encoder left to Mosio, forced to the hardware one, and forced to software. Each render runs twice; the times, the
# encoder Mosio used, the canvas stages and the file sizes go to $1/out/summary.tsv, the first video of each to $1/out.
# Runs anywhere `mosio` is installed (npm i -g @usemosio/cli).
set -u
# MOSIO=/path/to/mosio uses that binary (e.g. ./target/release/mosio after cargo build); default: mosio on PATH
MOSIO=${MOSIO:-mosio}
# MOSIO_BENCH_NO_CANARY=1 skips the determinism canary (macOS fails it on this scene at master; the time is still wanted)
CANARY=""; [ "${MOSIO_BENCH_NO_CANARY:-}" = 1 ] && CANARY=--no-canary
ROOT=${1:-$HOME/mosio-bench}; OUT=$ROOT/out; mkdir -p "$OUT"
HERE=$(cd "$(dirname "$0")" && pwd)
mk() { # mk <dir> <webgl>
  rm -rf "$1"; mkdir -p "$1/assets"; cp -r "$HERE/scenes" "$1/"; cp "$HERE/assets/scene.js" "$1/assets/scene.js"
  cp "$HERE/assets/photo.jpg" "$1/assets/photo.jpg"
  local r=""; [ "$2" = gpu ] && r=', "renderer": {"webgl": "gpu"}'
  cat > "$1/mosio.json" <<JSON
{"mosio": 1, "name": "bench", "width": 1080, "height": 1920, "fps": 30, "seed": 1, "background": "#0b0b0f",
 "libraries": ["three@0.187.0"], "assets": ["assets/photo.jpg", "assets/scene.js"], "audio": [], "shared": [],
 "transitions": [], "scenes": [{"id": "main", "frames": 300, "src": "scenes/main.html"}]$r}
JSON
}
mk "$ROOT/sw" swiftshader; mk "$ROOT/gpu" gpu
printf 'project\tquality\thw\trun\tsecs\tok\tcode\tcapture\tencoder\tbytes\tencode_wait\tdraw_element\tload\n' > "$OUT/summary.tsv"
# BENCH_COOL=<seconds> pauses before every render so a fanless laptop starts each one cool (default 20 on macOS, 0
# elsewhere); the thermal state before each render goes to $OUT/thermal.log (macOS)
COOL=${BENCH_COOL:-$([ "$(uname)" = Darwin ] && echo 20 || echo 0)}
one() { # one <project> <quality> <hw|-> <run>
  local p=$1 q=$2 hw=$3 n=$4 name="$1-$2-$3-$4"
  [ "$COOL" -gt 0 ] && sleep "$COOL"
  if [ "$(uname)" = Darwin ]; then { echo "== $name $(date +%T)"; pmset -g therm 2>/dev/null | grep -iE 'limit|warning|level'; } >> "$OUT/thermal.log"; fi
  local t0 t1; t0=$(date +%s.%N 2>/dev/null || date +%s)
  ( cd "$ROOT/$p" && if [ "$hw" = - ]; then unset MOSIO_CANVAS_HW; elif [ "$hw" = raw ]; then unset MOSIO_CANVAS_HW; export MOSIO_CANVAS_OUTPUT=raw; else export MOSIO_CANVAS_HW=$hw; fi
    "$MOSIO" render . --no-cache $CANARY --quality "$q" -o "out/$name.mp4" > "$OUT/$name.json" 2> "$OUT/$name.err" )
  t1=$(date +%s.%N 2>/dev/null || date +%s)
  node -e '
    const [f, p, q, hw, n, t0, t1, mp4] = process.argv.slice(1); const fs = require("fs");
    let j = {}; try { j = JSON.parse(fs.readFileSync(f, "utf8")); } catch {}
    const e = j.execution || {}, s = e.canvas_stages || {};
    let bytes = ""; try { bytes = fs.statSync(mp4).size; } catch {}
    console.log([p, q, hw, n, (t1 - t0).toFixed(1), j.ok, j.code || "", (e.capture || {}).mode || "",
      JSON.stringify(e.canvas_encoder || ""), bytes, s.encode_wait ?? "", s.draw_element ?? "", s.load ?? ""].join("\t"));
  ' "$OUT/$name.json" "$p" "$q" "$hw" "$n" "$t0" "$t1" "$ROOT/$p/out/$name.mp4" >> "$OUT/summary.tsv"
  [ "$n" = 1 ] && cp "$ROOT/$p/out/$name.mp4" "$OUT/" 2>/dev/null
  tail -1 "$OUT/summary.tsv"
}
# BENCH_SET=gpu: only the GPU project (master, fast auto, fast prefer-hardware, fast prefer-software, and fast with
# raw frames encoded by Mosio instead of the page encoder: MOSIO_CANVAS_OUTPUT=raw), one run each
if [ "${BENCH_SET:-}" = gpu-fast ]; then
  one gpu fast - 1; one gpu fast prefer-software 1
elif [ "${BENCH_SET:-}" = gpu ]; then
  one gpu master - 1; one gpu fast - 1; one gpu fast prefer-hardware 1; one gpu fast prefer-software 1; one gpu fast raw 1
else
  for p in sw gpu; do
    for n in 1 2; do one $p master - $n; one $p fast - $n; one $p fast prefer-hardware $n; done
    one $p fast prefer-software 1
  done
fi
column -t -s $'\t' "$OUT/summary.tsv" || cat "$OUT/summary.tsv"
# Quality: VMAF of every first-run video against the CPU master (png) render, when ffmpeg has libvmaf
REF="$OUT/sw-master---1.mp4"
if [ -f "$REF" ] && ffmpeg -hide_banner -filters 2>/dev/null | grep -q libvmaf; then
  printf 'video\tvmaf_vs_cpu_master\n' > "$OUT/vmaf.tsv"
  for v in "$OUT"/*-1.mp4; do
    s=$(ffmpeg -i "$v" -i "$REF" -lavfi "[0:v]scale=out_range=tv,format=yuv420p[a];[1:v]format=yuv420p[b];[a][b]libvmaf" -f null - 2>&1 | grep -oE 'VMAF score: [0-9.]+' | grep -oE '[0-9.]+$')
    printf '%s\t%s\n' "$(basename "$v" .mp4)" "${s:-?}" >> "$OUT/vmaf.tsv"
  done
  column -t -s $'\t' "$OUT/vmaf.tsv" || cat "$OUT/vmaf.tsv"
else
  echo "VMAF skipped (no libvmaf in ffmpeg, or the CPU master render failed)"
fi
