# Hook validation

## Current target

- LiveContainer repository: https://github.com/LiveContainer/LiveContainer
- Nightly commit inspected: `527ea7ec64b4a2ac9de4016cc7d20969a32e81f1`
- Hook target: Objective-C class method
  `+[LCUITweakHelper registerTabBarItem:tag:tabBarText:tabBarSystemImage:]`

## Why this timing is viable

LiveContainer loads `LiveContainerSwiftUI.framework` before starting `TweakLoader`. The tweak loader then loads the selected `UIAddOns` directory. The built-in `LCSourceManagerAddOn.dylib` is loaded separately after the tweak loader returns.

This gives a custom Dylib loaded from `Documents/Tweaks/UIAddOns` an opportunity to replace the class method implementation before the built-in Source Manager registers the `sources` tab.

The tab controller store caches controllers by tag, so interception must happen before the first Sources controller is created. This implementation hooks registration, not the controller store.

## Probe behavior

When the original AddOn registers the `sources` tab, this Dylib substitutes a small UIKit probe controller. Other tab registrations pass through unchanged. The original `source://` URL handler registration is not replaced.

This is deliberately only a hook probe. The probe controller does not yet reproduce the original Sources screen or consume pending source deep links. Do not treat it as a feature-complete replacement.

## Runtime log markers

- `Hook installed for LCUITweakHelper Sources registration`
- `intercepted Sources tab registration`
- `replacement Sources controller created`

All three markers should appear in the expected order across startup and first tab display.

## Build

Run `make` on macOS with Xcode command-line tools installed. The output is `build/LC-AppStore-Sources.dylib`.

The artifact is not code-signed or packaged for installation by this workflow. On-device validation is still required.
