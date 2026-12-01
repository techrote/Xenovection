# Final corrected evaluator: scene measurements

Source `ab7cc9df4a9349252b798e9b726e081acdc32f28`; tree `e682a5e7e7ae546b9d0576f8ac1ff5cee5d1cb18`; Windows run [46557504481](https://github.com/techrote/Xenovection/actions/runs/46557504481). Draft/HOLD pending owner evaluation.

Device: llvmpipe (LLVM 23.1.6, 256 bits), four software threads, four logical processors on AMD EPYC 7763. Actual render target **1000×625**; logical canvas 1440×900. Every scene records VSync Enabled fallback. These 90-frame live-scene samples describe their captured evolving states and are not a neutral cross-scene benchmark. No physical TITAN RTX measurement is implied.

| Scene | Wall p50 / p95 / p99 ms | Software render mean ms | App update mean ms | Draws | Shared ticks | Living population |
|---|---:|---:|---:|---:|---:|---:|
| vortex_lattice | 164.445 / 170.673 / 171.317 | 150.464 | 12.359 | 2 | 599 | 0 |
| atmospheric_river | 80.109 / 81.212 / 84.466 | 70.710 | 5.921 | 2 | 362 | 0 |
| pressure_garden | 122.908 / 153.432 / 156.627 | 90.583 | 35.974 | 7 | 582 | 42 |
| dendritic_tide | 53.377 / 58.770 / 59.404 | 38.965 | 9.150 | 4 | 229 | 27 |
| glass_mycelium | 90.914 / 101.480 / 109.537 | 66.833 | 22.319 | 6 | 412 | 42 |
| signal_prairie | 74.707 / 90.851 / 100.840 | 58.334 | 15.369 | 5 | 344 | 144 |
| colony_front | 101.068 / 128.352 / 141.398 | 71.013 | 28.328 | 5 | 412 | 119 |
| spectral_reef | 161.973 / 182.627 / 184.284 | 128.656 | 34.784 | 7 | 599 | 27 |
| optical_bloom | 147.623 / 153.595 / 156.600 | 133.817 | 12.287 | 3 | 599 | 0 |
| fog_skeleton | 119.725 / 125.962 / 126.595 | 106.528 | 11.236 | 2 | 545 | 0 |
| defect_loom | 53.898 / 55.103 / 56.468 | 45.555 | 4.375 | 2 | 244 | 0 |
| luminous_estuary | 207.389 / 237.759 / 242.689 | 159.464 | 47.255 | 7 | 599 | 104 |

`scene-profiles.json` contains source-bound metrics and original profile/image/log hashes. Static allocation counters reported zero in the exported application and are unavailable memory measurements. Final and baseline runners have different CPU models; their timings should not be read as a performance regression comparison.
