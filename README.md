# Rounded Screenshot

A native macOS app that rounds the corners of screenshots and other images, with transparent corners, in batches.

- Developer: Grass
- Version: 1.1
- Repository: https://github.com/grass12d2/rounded-screenshot

## Features

- Add images or folders with the toolbar, the File menu (⌘O, ⇧⌘O) or drag and drop.
- Folders are scanned recursively in the background. The scan skips:
  - hidden files;
  - app bundles and other packages;
  - system folders;
  - earlier `-rounded` outputs.

  Symlink loops can't hang the scan, and unreadable folders are reported without stopping it.
- The same file is never queued twice, even when it's reached through a symlink or hard link.
- Input formats are PNG, JPEG, HEIC, HEIF, TIFF, BMP, GIF and WebP. Animated GIFs use their first frame only, and the app says so.
- Output is always PNG with an alpha mask.
  - It keeps the image's pixel dimensions.
  - It keeps existing transparency.
  - It keeps the colour profile (for example Display P3).
  - It keeps 16-bit depth and DPI.
  - It applies EXIF orientation exactly once.
- Corner radius:
  - The default is 40 px. Use the slider (0–100), type an exact value, or use the stepper (up to 5000).
  - The radius is remembered between launches.
  - It is limited automatically to half the image's shorter side.
- The before/after preview draws on a checkerboard and uses the same renderer as the export.
- Save next to each original (the default), or choose one output folder for the batch. The output folder isn't stored between launches.
- Existing files are never overwritten. Outputs are named `name-rounded.png`, then `name-rounded-2.png`, `-3` and so on. Each file is created atomically with `O_EXCL`.
- Batch processing:
  - shows progress and the current file;
  - can be stopped with ⌘.;
  - continues past failures, which are shown with readable messages;
  - can retry failed items;
  - ends with a summary and Show in Finder, which works even when outputs are spread over several folders.
- Light, Dark or System appearance, chosen in Settings (⌘,).
- Choose the app's language in Settings (⌘,), independently of macOS. The app restarts to apply it. "System Default" follows the language order in System Settings.

All processing happens on your Mac. The app makes no network requests and has no telemetry. The only link it opens is the repository, from the About window or the Help menu.

## Languages

| Language | Code |
| --- | --- |
| English | `en` |
| Русский (Russian) | `ru` |
| 简体中文 (Simplified Chinese) | `zh-Hans` |
| Tiếng Việt (Vietnamese) | `vi` |

All strings live in the String Catalog `RoundedScreenshot/Localizable.xcstrings`. To add a language, add it in the catalog in Xcode and translate every string, then add its code to `AppLanguage` in `RoundedScreenshot/Model/AppInfo.swift`.

## Requirements

- macOS 14 Sonoma or later, Apple silicon (arm64). On macOS 26 and later the toolbar uses the Liquid Glass style.
- Xcode 27 to build. No third-party packages or external tools are used.

## Build and test

```sh
xcodebuild -project RoundedScreenshot.xcodeproj -scheme RoundedScreenshot -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
xcodebuild test -project RoundedScreenshot.xcodeproj -scheme RoundedScreenshot \
  -destination 'platform=macOS,arch=arm64'
```

The app is built at `build/Build/Products/Release/Rounded Screenshot.app`.

The tests use Swift Testing. They only read and write fixtures that they generate in a temporary directory.

## Signing and sandbox

- **Ad-hoc signing.** The project is signed ad hoc (`Sign to Run Locally`). It isn't set up for notarization or distribution. To distribute the app, choose your own team and Developer ID in Xcode.
- **App Sandbox is off.** The default mode writes the output next to each original. That includes single files dropped from anywhere, whose parent folder a sandboxed app can't write to without asking again for every folder. The app reads only the files and folders you give it, and writes only new `-rounded` PNGs.

## App icon

The icon is an Icon Composer document, `RoundedScreenshot/AppIcon.icon`. Its layer artwork is drawn by a CoreGraphics script, which you can run to regenerate it:

```sh
swift Tools/GenerateIcon.swift RoundedScreenshot/AppIcon.icon/Assets
```

## License

Released under the MIT License. See [LICENSE](LICENSE).
