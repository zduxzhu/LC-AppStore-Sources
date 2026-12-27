# Hook validation and implementation status

## Target
- LiveContainer: https://github.com/LiveContainer/LiveContainer
- Hook target: `+[LCUITweakHelper registerTabBarItem:tag:tabBarText:tabBarSystemImage:]`
- This project remains a standalone UIAddOn Dylib. It does not patch LiveContainer's executable or modify the built-in Source Manager AddOn.

## Current implementation
The Dylib intercepts registration of the `sources` tab and supplies a UIKit navigation controller with a native, grouped-card source manager.

Implemented:
- Reads source URLs from `UserDefaults.standard` key `LCAltStoreSourceURLs`.
- Reads and writes the existing `Caches/AltStoreSourceCache` JSON cache, using SHA-256 of the absolute source URL as the filename.
- Displays source name, subtitle/description, icon, app count and host.
- Refreshes source JSON from the network.
- Adds a source URL and removes a source, updating the existing defaults key and cache.
- Shows cached data immediately while refreshing in the background.

## Known limitations in this iteration
- App installation and browsing individual apps are not implemented yet.
- The original `source://` URL handler remains registered, but this replacement controller does not yet consume its pending deep link.
- Local file URL sources and richer source validation/error presentation need additional testing.
- This is a first functional UI iteration; verify on the target LiveContainer Nightly build before relying on it.

## Build
Run `make` on macOS with Xcode command-line tools installed. Output:
`build/LC-AppStore-Sources.dylib`

The GitHub Actions workflow builds an unsigned arm64 iOS Dylib artifact. A successful CI build is not equivalent to on-device validation.
