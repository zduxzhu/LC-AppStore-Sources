# LC-AppStore-Sources

An independent Dynamic Library (Dylib) add-on for LiveContainer that redesigns the built-in Sources tab with an App Store-inspired interface.

## Development status

Early research and hook-validation stage. No LiveContainer source files are modified by this project.

## Compatibility baseline

LiveContainer Nightly, initially inspected at commit `253799adc4e728aa5fa12920177de5d5b3d9cfdb` (2026-12-27). The moving `nightly` tag must be rechecked before each release.

## Project constraints

- Pure Dylib add-on; do not patch or rebuild the LiveContainer host app.
- Do not modify or replace the original `LCSourceManagerAddOn`.
- Preserve the existing `source://` URL handling behavior.
- Validate hook timing and tab-controller caching before implementing the redesigned UI.

## Status

Hook validation has not yet been implemented or tested on-device.
