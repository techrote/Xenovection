# Truthful screenshot feedback and workspace-specific Help

The native probe passes **17/17 checks with 24 actual input events** after the screenshot and Help corrections. The existing catalogue and Help keyboard probe passes **38/38 with 148 input events**. Actual PNG encoding and production file replacement pass **18/18 checks** across ordinary and process-constrained writes; a final ordinary source rerun also passes **9/9**. These are local Linux source observations on the commits identified in `context.json`, using software Vulkan and Dummy audio. They do not qualify a later Windows package or physical owner hardware.

## What changed

F12 reports the full destination after a successful write. A failed write replaces the preceding Saved message with an explicit failure and full destination. The image is encoded to a PNG buffer and written through the shared verified replacement utility, so a failed replacement retains an earlier complete screenshot. Explicit `_capture(path)` calls still replace the requested destination on success.

Default F12 names include wall-clock seconds, process identity and a monotonically increasing local microsecond value. Two actual press/release pairs before the next draw retain two separate files. This local naming state does not consume the simulation random stream. Existing destination files and directories are skipped.

F1 now presents a Planar Ecology guide while that workspace is active. It explains the actual F5/F6 initial-configuration file, R restart semantics, F10 observations and the inactive instrument F8/F12 shortcuts. Returning to the instrument restores its existing guide and bindings. Keyboard reading focus, Home, End, Page Up, Page Down, arrows, Tab and Escape remain available.

## Adverse observations remain visible

`collision-before.json` records the burst probe against the application before unique naming. It passed 16/17 checks: two successful F12 calls wrote the same second-resolution pathname and retained only one PNG. The final probe passes the added distinct-files assertion.

`keyboard-initial-selection-adverse.json` retains the first 36/38 keyboard run. Both failures concerned an initial-selection assumption in the test: filtering for “estuary” correctly retained the active Estuary Succession scene, which is the last of two results, so Down had nowhere to move. All Help checks already passed. The test now sends an actual Up key before checking the Down/Up pair; there was no catalogue product change for this observation.

Earlier native guidance and stale-success defects are retained separately in `../documented-controls-adverse/`. That reproduction used an isolated missing-parent-directory fault. The corrected native probe uses a destination occupied by a directory, which is portable and leaves engine log handling undisturbed. It invokes the actual Main capture path for this failure; F12 itself is exercised for both successful captures.

## Real PNG write faults

`png-write-limit.json` contains an ordinary child process and a child limited to 4,096 bytes per file. The seeded test image encodes to 12,445 bytes and decodes back to every original pixel. Under the limit, the production writer refuses both replacement attempts and preserves the exact earlier 92-byte PNG, with no staging files left behind.

The separate direct `Image.save_png` control returns error 20 and leaves a truncated 4,096-byte file. It **does not falsely report success** in this observed PNG case. Its failure still destroys the prior destination because it writes directly; the verified production path preserves that file. The expected direct-control engine error remains in the constrained raw log. The file-size limit belongs only to the Godot child process; this is not a host-wide setting or a claim about physical disk exhaustion.

## Captures and dimensions

The four retained final PNGs were visually reviewed. The planar guide has the correct heading and controls; the failure toast visibly replaces Saved and displays the destination; the instrument guide remains keyboard-scrollable; and the filtered catalogue retains its active scene and favourite.

Both native probes request and report an actual window size of 1,000 × 650. Their captured images are independently measured at 1,000 × 625; the keyboard receipt reports a 1,440 × 900 logical viewport. No assertion equates window, logical viewport and image dimensions. `context.json` records each image's actual dimensions, file hash, exact application tree, probe version and reproduction commands.
