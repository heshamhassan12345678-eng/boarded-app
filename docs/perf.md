# Speed measurements

The benchmarks live in `tool/perf/bench_test.dart`. Run them with:

    flutter test tool/perf/bench_test.dart

They use a full board as a teacher might leave it after a lesson (`tool/perf/boards.dart`):
- 3,000 handwritten pen lines with pressure, about 240,000 points;
- 300 highlighter marks;
- 150 shapes partly rubbed out.

Each number is the median of several runs, on this build machine: an ARM64 Android device with 6 cores and
12 GB, using Flutter's test engine, which draws on the CPU. A low-end tablet is several times slower, so the
**ratios** matter more than the absolute numbers. Drawing times are what the CPU spends; on a device the GPU
does part of that work.

## Baseline (v0.4.0)

| What | Time | Why it lags |
|---|---|---|
| One pen movement while writing, with pressure, 50 / 500 / 2,000 points so far | 0.67 / 1.76 / 1.90 ms | The whole line is rebuilt on every movement, several times per frame with a stylus |
| The same without pressure (finger, mouse) | 0.02 / 0.08 / 0.23 ms | |
| One frame while moving, the whole board in view (25%) | 60.3 ms | Everything is redrawn on every frame of a pan or pinch |
| One frame while moving, zoomed in (300%) | 4.1 ms | |
| Finishing a line on a full board | 3.7 ms | The whole board is recorded again |
| **Autosave of a full board** | **212 ms** | The app freezes about 1 s after every pause in writing |
| PDF page pictures in memory (60 pages, 1,920 px pane) | 234 MB | 8 pages of about 2,400 × 3,200 px are kept |

## After the fixes (v0.4.1)

Filled in as each fix lands.
