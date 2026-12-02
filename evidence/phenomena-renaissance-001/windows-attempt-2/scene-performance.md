# Baseline scene measurements

Source b891be6c46e4fc9376d96b12980b8566c0fa0dc5; tree a24f3c628d93d60a5880da3be0e18d31724714a1. Native Windows llvmpipe, four logical processors, actual target 1000 x 625. These are 90-frame software-renderer captures of evolving scenes. VSync Enabled fallback applies throughout. No physical TITAN RTX claim.

| Scene | Wall p50/p95/p99 ms | Software render mean ms | App update mean ms | Draws | Shared ticks | Living population |
|---|---:|---:|---:|---:|---:|---:|
| phenomena.vortex_lattice | 103.783 / 107.367 / 137.259 | 95.551 | 6.097 | 2 | 471 | 0 |
| phenomena.atmospheric_river | 47.461 / 49.995 / 51.892 | 42.710 | 2.592 | 2 | 219 | 0 |
| phenomena.pressure_garden | 74.475 / 86.876 / 118.737 | 61.137 | 12.415 | 7 | 338 | 42 |
| phenomena.dendritic_tide | 27.134 / 33.130 / 35.912 | 22.578 | 3.255 | 4 | 131 | 27 |
| phenomena.glass_mycelium | 49.262 / 59.769 / 73.497 | 39.405 | 7.625 | 6 | 228 | 42 |
| phenomena.signal_prairie | 48.112 / 62.882 / 93.817 | 40.585 | 7.595 | 5 | 239 | 144 |
| phenomena.colony_front | 60.600 / 74.469 / 81.529 | 48.306 | 10.211 | 5 | 262 | 115 |
| phenomena.spectral_reef | 95.798 / 100.545 / 101.586 | 78.953 | 14.666 | 7 | 433 | 27 |
| phenomena.optical_bloom | 86.401 / 89.955 / 108.605 | 79.667 | 4.900 | 3 | 390 | 0 |
| phenomena.fog_skeleton | 75.965 / 77.345 / 78.574 | 68.511 | 4.641 | 2 | 342 | 0 |
| phenomena.defect_loom | 29.647 / 31.760 / 32.762 | 25.715 | 1.956 | 2 | 142 | 0 |
| phenomena.luminous_estuary | 136.636 / 152.808 / 157.498 | 104.925 | 28.453 | 7 | 556 | 124 |

Zero static-allocation counters in this export are unavailable measurements, not zero memory use. Exact raw-profile and image hashes are in scene-profiles.json.
