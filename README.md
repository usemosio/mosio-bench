# mosio-bench

Render-speed and quality test for [Mosio](https://www.npmjs.com/package/@usemosio/cli) on your own machine (macOS, Linux, Windows Git Bash). It compares **CPU vs GPU** and **screenshot (png) vs canvas** on the same 1080×1920, 300-frame scene. You don't build anything.

## Run

```bash
npm i -g @usemosio/cli && mosio setup      # needs 1.0.0-next.7 or newer
git clone https://github.com/usemosio/mosio-bench && cd mosio-bench
MOSIO_BENCH_NO_CANARY=1 ./run.sh ~/mosio-bench-out
```

`MOSIO_BENCH_NO_CANARY=1` is required on macOS. Without it, png renders fail the determinism canary (a known issue).
It takes about 5–15 minutes.

To test your own build instead of the npm one: `MOSIO=/path/to/target/release/mosio ./run.sh ~/mosio-bench-out`

## Mac diagnosis

If canvas (`fast`) is much slower than png on a Mac, run this too (about 5 minutes, on the charger):

```bash
./mac-diag.sh
```

It runs the GPU set twice, normally and under `caffeinate` (so macOS does not throttle the render), records the power
state, and prints a zip to send back.

On a Mac each render starts after a 20 s pause (`BENCH_COOL=0` skips it) so a hot, fanless laptop does not make the
later modes look slower, and `out/thermal.log` records the thermal state before each render.

## Results

- `~/mosio-bench-out/out/summary.tsv`: seconds, ok/error code, capture mode (png/canvas), encoder (hw/sw), file size and canvas stage timings for each run.
- `~/mosio-bench-out/out/vmaf.tsv`: quality of each mode against the CPU png render. Written only when your ffmpeg has libvmaf.
- `~/mosio-bench-out/out/*-1.mp4`: the first video from each mode, to watch side by side.

## Names

| prefix / part | meaning |
|---|---|
| `sw-*` | CPU (SwiftShader, no GPU) |
| `gpu-*` | GPU profile |
| `master` | screenshot (png) capture |
| `fast` | canvas capture |
| `prefer-hardware` / `prefer-software` | canvas encoder forced to hardware / software |
| `-` | encoder chosen by Mosio |
