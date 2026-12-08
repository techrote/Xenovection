extends RefCounted
## Govern the artistic transparent stack when conservative bounds coincide.
## This is a deterministic compositing convention, not sorted multi-hit optical
## transport. Opaque depth tests remain active for every participating material.
const ATMOSPHERE := -10
const TERRAIN := -2
const PRESSURE := -1
const OPTICAL_FILM := 0
const CANOPY := 1
const FIELD_FILAMENT := 2
const LIVING_FILAMENT := 3
const INSTANCE_TIE_OFFSET := 0.0001
