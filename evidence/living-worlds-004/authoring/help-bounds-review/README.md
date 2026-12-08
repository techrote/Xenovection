# Planar Help bounds review: no overflow found

This read-only native review resolves a visual question about the retained Planar Help capture. Text from the underlying Ecology panel appeared to extend beyond the Help background. The application at frozen candidate `d8d3121ee43718cf8e37bf9fae913415b863872e`, tree `4838a2557ed74f1719a860c7e3a3d2ba7b2176ed`, was unchanged for the review.

All **seven assertions pass**. The popup has logical position `(330, 140)` and size `780 × 620`. Its image bounds are approximately `x229.17–770.83`, `y97.22–527.78`. The scroll viewport is `(32, 76, 716, 484)` relative to the popup; the RichTextLabel is `(32, 76, 716, 460)`. Measured text content width is 712, within the label's 716 width. Word wrapping is active, and both the scroll viewport and the label clip their children/content.

The probe opens the ordinary planar guide, lets its layout settle, and freezes application process callbacks only to keep the diagnostic pixel comparison stable. It captures the guide, hides only the RichTextLabel body, confirms unchanged popup and scroll geometry, and captures the control. **47,402 pixels change, all inside the guide rectangle; zero pixels outside the popup change.** The actual rightmost body-text pixel is `x744`, within the popup's `x770.83` edge. The right-side Ecology labels remain visible in `guide-hidden.png` and account for the initially suspected overflow. Both images were visually reviewed.

The native window requests and reports `1000 × 650`; the logical viewport is `1440 × 900`, and both images are `1000 × 625`. These dimensions are recorded independently. The run uses Linux llvmpipe software Vulkan and Dummy audio. It exited with code zero and left the frozen checkout clean. This is a local layout/pixel control, not a Windows or physical-device qualification, and it proposes no product change.

`native.json` and `native.log` preserve the complete seven-check observation. `probe.gd` preserves its exact diagnostic procedure; it is not a newly required application qualification script. `context.json` binds the exact source/tree, command and all raw artifact hashes.
