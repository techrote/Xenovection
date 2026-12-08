# Completed narrow allocator comparison

Two separate native application processes completed normally on Linux Vulkan
Forward+ / llvmpipe LLVM 19.1.7. One only observed allocator accounting; the
other additionally requested `malloc_trim(0)` after Main had been released.
Both used unchanged application source
`f8716fdd3359ad7c4e848e69ff1cf3e06884cbe4`, tree
`76b4addf498dd785d175b2c6724a6210e20bff57`. The [before](context-before.json)
and [after](context-after.json) manifests bind the application and diagnostic
bytes. Both repository checks were clean.

This deliberately smaller workload reached the allocator observation that the
[earlier Scientific/Stress attempt](../allocator-attempt-incomplete/summary.json)
never reached. That earlier attempt remains incomplete, with an unexplained
signal 9 and no allocator result. These new processes do not complete or
retroactively explain that attempt.

## Workload and controls

The [probe](probe.gd.txt) constructs Main, disables Main and ecology processing,
selects the inherited Scientific preset once, pauses its bus, hides the UI and
renders twelve frames. It saves an 800×600 image, frees Main, waits for a
ten-second timer, records the remaining engine objects, then requests the
allocator observation. It records once more two seconds after the response.
There are no Scientific/Stress pairs, catalogue sweeps or advancing simulation
in this probe. Actual elapsed observation times are in the phase records.

Each Godot child receives a fresh requested `XDG_DATA_HOME`, `XDG_CACHE_HOME`
and `MESA_SHADER_CACHE_DIR`. This isolates those requested locations; it does
not establish identical internal driver or allocator state. The same small
diagnostic library and observer thread are present in both processes. The
library is supplied only to the Godot child through `LD_PRELOAD`, and is never
part of the application or owner package. The no-op condition is selected by
`XENO_ALLOCATOR_MODE=observe`; its `trim_return=-1` means no trim was attempted.

The [monitor](monitor.py) samples only its own Godot child approximately every
100 ms, with explicit 1,700,000 kB RSS and 120-second process budgets. Neither
budget was reached. The enclosing graphical launcher has a separate
150-second limit. The two runs were sequential, with one observation per
condition, rather than a repeated or randomized experiment.

## Observed results

The [summary](summary.json) uses samples in the one second immediately before
the allocator operation and from 0.5 to 1.5 seconds after it. Each window has
ten samples. Linux `/proc` kB values here represent 1024-byte units.

| Condition | Median RSS before, kB | Median RSS after, kB | Change, kB | Peak sampled RSS, kB | Process exit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Observe only | 712,404 | 712,416 | +12 | 719,024 | 0 |
| Explicit trim | 710,884 | 592,124 | −118,760 | 717,444 | 0 |

The trim returned 1 in approximately 12.36 ms. Its process RSS fell by about
116.0 MiB across the selected windows. The no-op process remained effectively
flat over the same relative windows. This is a concrete example of resident
memory that could be released following an explicit allocator request in this
small workload. It does not identify allocation ownership or establish that
the same operation would explain or remedy the much larger repeated-scene
residency previously observed.

Before the observation, both processes report one live node, 1,574 objects and
zero orphan nodes after Main release. Engine static allocations are 96,377,633
and 96,377,721 bytes respectively. Immediately before trim, allocator accounting
reports 623,337,472 arena bytes, including 450,469,952 used and 172,867,520 free
arena bytes, plus 17,530,880 separately mapped bytes. Raw `mallinfo2` counts and
full `malloc_info` XML are retained before and after each operation. These
categories must not be equated with application ownership or process RSS.

Both pre-intervention images are byte-identical, SHA-256
`ab47294d8cb0e0ce03475ce70bf060a35d0a00b52f93196976bcee421ac8203b`.
The observed image and window dimensions are both 800×600. The historical
source specimen hash remains unchanged in both processes. Neither log contains
an engine error, script error or leaked-instance warning.

![Scientific preset before the allocator observation](observe/scientific.png)

## Reproduction and limits

Copy `probe.gd.txt` to a scratch `.gd` file outside the tracked application.
Build the retained helper with a GNU/Linux toolchain supporting `mallinfo2`:

```sh
gcc -shared -fPIC -O2 -Wall -Wextra -Werror -pthread allocator_probe.c -o allocator_probe.so
```

The executed helper binary SHA-256 was
`9d4a1febc33e019930bfb7174cad037df406ed88d61ac0bc5756dc569b43a1c5`.
Keep that library beside `monitor.py`. Set `XENO_MEMORY_OUTPUT` to a new absolute
directory and `XENO_MEMORY_MODE` to `observe` or `trim` before each run. Invoke
the monitor as the graphical launcher's command, passing the Godot arguments
`--path app --audio-driver Dummy --rendering-method forward_plus
--rendering-driver vulkan --disable-vsync --script ABSOLUTE_PROBE_PATH`.
The local launcher used the explicitly selected extracted Mesa ICD and library
directory, with four software renderer threads. Adapt those machine-specific
paths when reproducing.

No production allocator call, cache policy or memory threshold was changed.
The added observer thread and diagnostics themselves can perturb allocations.
This witness is neither a physical-GPU measurement nor a throughput result,
long-session plateau, leak diagnosis or proposal to call `malloc_trim` during
normal application use. The broader native residency concern remains open.
