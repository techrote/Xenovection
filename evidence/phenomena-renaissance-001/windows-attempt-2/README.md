# Windows attempt 2: passing baseline, subsequently superseded

Run [46553284106](https://github.com/techrote/Xenovection/actions/runs/46553284106) passed **132/132 qualification stages**. Independent archive inspection also passed. These results apply only to source `b891be6c46e4fc9376d96b12980b8566c0fa0dc5`, tree `a24f3c628d93d60a5880da3be0e18d31724714a1`.

The subsequent candidate `ab7cc9df4a9349252b798e9b726e081acdc32f28` fixes Escape during held painting and tightens imported-history capacity checks. This baseline does not qualify the newer candidate. **Draft/HOLD** remains pending owner Windows 11 / TITAN RTX evaluation.

## Optics and volume

The original packed optical log records **47/47 checks**. A field disturbance changed 199,376 pixels; coupling-zero changed 0; opaque foreground error was 0 across 1,600 sampled pixels. Nine witness PNGs remain in the complete artifact. The technique clips opaque depth; it does not implement transparent multi-hit transport or calibrated optics.

Four raw volume profiles and logs are retained in `volume/`. The independent `volume-comparison.json` checks equal camera, clocks, global tier, field digest/geometry, 120 shared ticks and optical history moments/counters. Film is absent; only volume enablement and 16/28/40 samples change. Actual target: **1000 x 625**, logical canvas: 1440 x 900. Device: **llvmpipe (LLVM 23.1.6, 256 bits)**, four logical processors. All logs report **VSync Enabled fallback**.

Off / 16 / 28 / 40 sample wall p50/p95 (ms): **15.007/15.666**, **49.699/51.151**, **72.772/74.390**, **94.344/95.632**. Each has 90 measured frames after 30 render warmup frames. These are software-renderer costs; wall samples include scheduling and presentation. They do not establish TITAN RTX performance. All twelve live-scene measurements and exact original profile/image/log hashes are summarized in `scene-performance.md` and `scene-profiles.json`.

## Persistence and input

The extracted cross-domain soak passed **22/22 checks** across **18,000 shared 30 Hz ticks / 600 simulated seconds** and 45 spatial interventions. Total wall time: 46.349415 seconds. No invalid samples, bounds violations, resource-identity changes or topology changes occurred. Object count remained 6,049 over the last twelve samples. Exported Windows static-allocation counters reported zero and must be treated as unavailable, not zero memory usage. Population reached zero by the end under adversarial intervention: bloom/collapse, not an indefinitely self-sustaining colony.

The original GUI receipt reports **98/98 checks, 195 input events**. It precedes the newer Escape regression.

## Custody

Actions artifact **15445435373**: 72,721,519 bytes, outer SHA-256 `b021e24ea1b006488719c26063a44b0dda741ded7ab2605fba33534a9aaad28b`. Inner evaluator: 39,217,426 bytes, SHA-256 `6d14c0d669ac6d30b9da0ff53a5b0b34f67a6eb421c18d9dd8aa82e1757514a1`.

Independent inspection verified all 106 payload hashes, safe paths, no driver DLLs, AMD64 PE32+ executables, GDPC identity, exact specimen, 37 scenes / 24 patches, all twelve phenomena and 27 qualification custody entries. Static integrity and actual execution remain separate results. Raw receipts/logs are copied byte-for-byte; comparison summaries are explicitly derived. Complete original PNGs and the evaluator remain in the Actions artifact; binaries are not duplicated here.
