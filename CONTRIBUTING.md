# Working on zOrbit

Try the app before changing a gesture. An ordinary switch should work with one hand, the previous app should stay one press away, and icons should stay put while the key is held.

For a bug, include the macOS version, zOrbit version, shortcut, order mode and a short sequence of steps. Use placeholder app names when a screenshot or history could expose private work. [Report security issues privately](SECURITY.md).

## Build and test

Use macOS 14 or later with Xcode and Swift 6. There are no external Swift packages or signing credentials required for development. You can also open `Package.swift` in Xcode.

```sh
make test
make test-workspace
make run
```

`make run` builds an ad hoc signed bundle for your Mac. Quit any other copy of zOrbit first. The standard app shares its bundle identifier and preferences with the release. For a separate visual sandbox, try `make preview`.

| Command | Purpose |
| --- | --- |
| `swift test -c debug` / `make test` | Run the core and rendering tests in Debug or Release. |
| `make test-workspace` | Exercise the app list against simulated process changes, including multiple instances. No keyboard events are posted. |
| `make test-windows` | Exercise the shipping Accessibility code against two private test processes. Requires an already authorized test host. Checks title changes, duplicate names, closed windows and raising. The minimized attribute is simulated to avoid changing the Dock. No keystrokes or permission requests. |
| `ELECTRON_PATH=/path/to/Electron.app/Contents/MacOS/Electron make test-sessions` | Exercise the session provider against a local sidebar with synthetic conversations. Requires an authorized test host and a local Electron executable (tested with 40.10.6). This optional test never opens ChatGPT. Electron is only used for this fixture. |
| `make test-intel` | Run x86_64 tests using a separate test host. On Apple silicon, this requires Rosetta. |
| `make replay` | Print CSV results for [synthetic switching paths](Documentation/Ordering.md). |
| `make preview` | Explore the dial without switching apps. Tab moves, P cycles through Ink Mountains, Paper Eclipse and Daily Landscape, W toggles sample Safari windows, S changes size, T advances the clock, D changes day and Esc closes. |
| `swift run -c release OrbitStudio ink Local/InkProofs --system-only` | Render Ink Mountains with the same app and window cases as the Paper Eclipse proofs. Use the interactive preview to see the two ripples. |
| `swift run -c release OrbitStudio sessions Local/SessionProofs --system-only` | Render the collapsed and expanded session list with sample data. Uses the installed ChatGPT app icon without opening the app or reading any conversations. |
| `swift run -c release OrbitStudio windows Local/WindowProofs --system-only` | Render the same dial with the picker off, collapsed and expanded, plus small, paged, high-contrast and long-title cases. |
| `make proofs` | Regenerate design examples with icons from your Mac. This replaces the sample images in the working tree. |
| `make guide` | Build the standalone Chinese guide in `dist` with Python 3. |

On Swift 6.4, the package disables cross-module optimization for the two libraries in Release to avoid a compiler crash. Optimization within each module stays enabled.

### Foreground tests

Use an **idle, unlocked test desktop**. Quit zOrbit first. These tests launch their own apps, change foreground focus and send synthetic events. The full suite moves the pointer. macOS may require permission for the test runner to send events or record a test window. The shipping app has no recording component.

```sh
Tests/Integration/run.sh --basic
Tests/Integration/run.sh --order
Tests/Integration/run.sh --order --recent
make integration
make roster
```

The order tests use four independent apps. After learning Dune → Tide twice, they return to Dune from Ember. Two presses should reach Tide in Smart and Pine in Most recent. The roster test uses up to 30 processes and needs at least 800 pt of usable space on the shorter screen edge. `Tests/Integration/run.sh --record` is a separate opt-in demonstration recorder on macOS 15 and newer.

## Where to make a change

- [OrbitCore](Sources/OrbitCore) handles ranking, session state, geometry, paging, input and the daily palette.
- [OrbitKit](Sources/OrbitKit) draws the dial and handles pointer, scroll and keyboard interaction.
- [zOrbit](Sources/zOrbit) owns the menu bar, app activation, global shortcuts, panel and settings.
- [OrbitStudio](Sources/OrbitStudio) exports previews, icons, installation artwork and synthetic benchmarks.

Keep pull requests focused. Include a regression test for behavioral changes. For a visual change, compare the same icon count, time and selection before and after. Check the six o’clock position, long names and a second page.

## Packaging

Use a fresh checkout. Packaging replaces the local `zOrbit.app` and same-version files in `dist`. The optional disk image tools are installed under `.build` using `uv` or Python 3.11 and newer.

```sh
make dmg-tools
make dmg
make verify
```

This produces a local universal disk image. `make verify` checks the checksum, signatures, build number, architectures, installation layout and Applications shortcut. You can use `make dmg-tools PYTHON=python3.12` to choose the interpreter.

### Publishing a signed build

Only run `make release` when you intend to submit software to Apple. It requires a Developer ID Application signing identity, an existing [notarytool keychain profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) and the disk image tools. Keep credentials outside the repository.

```sh
make dmg-tools
CODE_SIGN_IDENTITY="Developer ID Application: Example (TEAMID)" \
  NOTARY_PROFILE="your-keychain-profile" make release
REQUIRE_NOTARIZATION=1 make verify
```

The release script requests secure timestamps, submits the app and then the disk image, staples both tickets and checks both artifacts with Gatekeeper. The checksum is generated after stapling. Publish the verified DMG and matching checksum from the same tagged source. Update the links in both READMEs when changing the release version.

### Publishing a notarized app as a ZIP

For a direct ZIP download, export the notarized universal app from Xcode using Developer ID. Place the exported bundle at the repository root and check its ticket before packaging it. Include only the app in the ZIP.

```sh
xcrun stapler validate zOrbit.app
version="$(plutil -extract CFBundleShortVersionString raw -o - Packaging/Info.plist)"
file="zOrbit-$version-macOS.zip"
mkdir -p dist
ditto -c -k --keepParent --norsrc --noextattr zOrbit.app "dist/$file"
(cd dist && shasum -a 256 "$file" > "$file.sha256")
REQUIRE_NOTARIZATION=1 ZORBIT_COMPARE_APP=1 Scripts/verify.sh "dist/$file"
```

The verifier unpacks the archive, compares the app with the export, checks both architectures and validates the app signature and ticket. Publish the ZIP with its matching checksum. Point both READMEs and the offline guide at the selected distribution format.
