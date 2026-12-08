# Third Windows candidate: owner audio initialization failure

[Run 47986314003](https://github.com/techrote/Xenovection/actions/runs/47986314003)
at source `d8d3121ee43718cf8e37bf9fae913415b863872e`, tree
`4838a2557ed74f1719a860c7e3a3d2ba7b2176ed`, **failed** after 131 passing
stages and one failing stage. The remaining campaign did not run. Its
[qualification receipt](qualification.json) and [review metadata](review.json)
retain that status without reinterpretation.

## Concrete failure

The new real extracted `This-PC` owner profile launched the packaged executable
through stock Windows PowerShell. The Godot child initialized Vulkan Forward+
on llvmpipe, completed 600 measured frames, saved its receipt and exited zero.
However, the hosted machine's default WASAPI audio initialization emitted:

```text
ERROR: Condition "hr != ((HRESULT)0x00000000)" is true. Returning: ERR_CANT_OPEN
ERROR: WASAPI: init_output_device error.
WARNING: All audio drivers failed, falling back to the dummy driver.
```

The strict owner checker correctly marked this process and suite as failed.
See the original [engine log](owner-native-hybrid-engine.log),
[stderr](owner-native-hybrid-stderr.log), [stdout](owner-native-hybrid-stdout.log),
[status](owner-native-status.json) and [measurement](owner-native-hybrid.json).
The process lasted 408.388 seconds. A successful exit and a written receipt do
not override the observed engine errors.

The receipt identifies a 1028×749 window, 1028×642 output image and 1440×900
logical canvas. It reports effective VSync enabled despite the launch request
to disable it, and a consistent measurement window. These are observed hosted
conditions, not physical owner performance. The hosted invocation needs to
request its dummy audio backend explicitly; engine-error filtering must remain
strict and normal owner defaults must retain their separate scope.

## Verified partial results

The earlier module-environment correction now has actual Windows evidence:
the [environment contracts](powershell-environment-contracts.json) passed
11 checks, and the [owner contracts](owner-profile-contracts.json) passed
44 checks under Windows PowerShell **5.1.26100.33822**. These receipts belong to
this source revision. The later 71-check owner helper is not present in this
artifact.

The downloaded [artifact](https://github.com/techrote/Xenovection/actions/runs/47986314003/artifacts/16137580780)
is 59,346,935 bytes, SHA-256
`f3bf9676ea9a68e8ee71b71af9177da2fd108fc9fd112baeb677f0825cdbb96b`.
Its inner evaluator is 39,721,280 bytes, SHA-256
`67007e3b8ad4a31febf80f59dd4301849ff6c60fcac7546299a2d3489d4a4399`.
The source-matched independent [archive verifier](independent-package.json)
checked all 134 payload hashes, 45 scenes, 32 patches, AMD64 PE32+ executables,
the Godot 4.7.2 PCK, 73 qualification custody entries and two fixed fixtures.
Archive integrity passed; complete application qualification did not.

Raw Windows JSON and log files are retained byte-for-byte. The smaller
`SHA256SUMS.json` describes these retained files, not the entire downloaded
artifact. Completed GUI and numerical witnesses may be inspected separately,
with this exact source identity and failed overall disposition.
