<p align="center">
  <img src="Design/Proofs/Icon.png" width="92" alt="">
</p>

<h1 align="center">zOrbit</h1>

<p align="center">
  <strong>A rotary app switcher for macOS.</strong><br>
  Tap to go back. Hold to choose. Apps sit around the ring. Pick a window or a ChatGPT session in the center.
</p>

<p align="center">
  <a href="https://github.com/z08-studio/zorbit/releases/download/v1.5.0/zOrbit-1.5.0-macOS.zip"><strong>Download for Mac</strong></a> ·
  <a href="https://github.com/z08-studio/zorbit/releases">Release notes</a> ·
  <a href="README.zh-Hans.md">简体中文</a>
</p>

<p align="center">
  <img src="Documentation/Images/zOrbit.webp" width="100%" alt="The highlight moves between Safari and zTodo. Two ripples spread beyond the teal ring while the mountain landscape stays still.">
</p>

## Take it for a spin

[Download zOrbit 1.5.0](https://github.com/z08-studio/zorbit/releases/download/v1.5.0/zOrbit-1.5.0-macOS.zip) for **macOS 14 or later**, on Apple silicon or Intel. The ZIP contains the universal app, signed with Developer ID and notarized by Apple.

Unzip the download, drag **zOrbit** into **Applications**, then launch it from there. If you’re upgrading, quit the old copy first. Your settings carry over. With two or more apps open, try a quick <kbd>⌥</kbd> <kbd>Tab</kbd>. You’ll switch straight back to the previous app, before the dial appears.

Keep **Option** held for a moment to see the dial. Each running app gets one slot, even if it has several windows.

| While holding Option | What happens |
| --- | --- |
| <kbd>Tab</kbd> or <kbd>Shift</kbd> <kbd>Tab</kbd> | Move one slot clockwise or counterclockwise |
| Point toward an icon | Select that part of the ring |
| Scroll or press <kbd>Page Up</kbd> / <kbd>Page Down</kbd> | Change pages when there are more apps than fit |
| Release Option | Switch to the highlighted app |
| <kbd>Esc</kbd> | Stay where you are |

The **orbit icon in the menu bar** opens settings. You can turn off pointer selection, change the shortcut, pause switching, or try the dial without holding a key.

## Ink Mountains

Ink Mountains is the default. Hold Option and tap Tab. The highlight moves immediately, the landscape stays still and two ripples fade outward over about two seconds. Rapid taps leave one pair of ripples. Opening the window list or turning on Reduce Motion in macOS stops the ripples.

You can also choose Paper Eclipse or Daily Landscape in **Settings → Center artwork**. Upgrades keep your previous choice if you picked one.

## Paper Eclipse

Hold Option, move from Safari to the next app with Tab, then press Shift Tab to come back. Safari is still in its slot. The sun, folded edge and ridges have changed shape. Press Tab quickly and each fold continues from where the last one left off. Open a window list and the scene settles so you can read the titles.

With Reduce Motion enabled, the new paper shape appears immediately.

## Choose a window within an app

**Off by default.** Turn on **Settings → Choose individual windows** and allow Accessibility access. You can still switch apps without granting access.

Say Safari has three windows. Hold Option and move to Safari. The count appears under its name. Release as usual to switch apps, or choose a particular window.

<p align="center">
  <img src="Design/Proofs/WindowSelection.png" width="792" alt="Safari stays in one slot. The center first shows three windows, then the list with the second window selected.">
</p>

- Use **↑ or ↓** to cycle from the main window. With two windows, either arrow selects the other one. Scrolling over the center works too.
- Click the count to open the list, then click a title. With pointer selection enabled, you can point at a row and release Option. A minus marks a minimized window. Confirming it asks the app to restore it.
- **Tab, Shift Tab, ← and →** still move between apps. **Esc** cancels the entire switch. Quick taps and app order stay the same.

The list includes ordinary windows exposed by the app through Accessibility. Multiple instances share one slot. Browser tabs are not separate entries.

For windows on other Spaces, zOrbit also checks the app’s main and focused windows. If Chrome stops listing a window, zOrbit can recheck a [recently seen window](PRIVACY.md) for up to five minutes. A window Chrome has never exposed may still be missing.

To try sample windows without permissions, run the preview from source.

```sh
swift run -c release OrbitStudio interactive --windows
```

## Choose a ChatGPT session

**Off by default.** Enable **Settings → Choose ChatGPT sessions** and grant Accessibility access. Keep the ChatGPT desktop sidebar open. This option works independently of window selection.

<p align="center">
  <img src="Design/Proofs/SessionSelection.png" width="792" alt="The ChatGPT count opens to a list of sample sessions. Run tests is selected, with a waveform marking a working task.">
</p>

Hold **Option**, select ChatGPT and press **↓**. The first row is the first working session, or the most recent chat when none are working. A waveform marks a working task, a bubble marks a recent chat, and a window icon marks a native window when both features are on. Move with **↑ ↓**, scroll over the center or click a row. Release Option to confirm or press **Esc** to cancel. Releasing without choosing a row still switches apps normally.

The dial shows up to eight sessions from the current sidebar, including Codex. It takes a snapshot when you highlight ChatGPT. If the sidebar is unavailable, ordinary app and window switching still work. This integration depends on the desktop app’s accessible sidebar structure.

## What happens on the second Tab?

Say you often jump from Notes to Safari to check a source. A message arrives, you reply, then return to Notes. The first Tab still takes you back to Messages. **Smart** order can put Safari one step further around the ring.

The current app sits at twelve o’clock. zOrbit arranges the other apps when you open the dial and keeps them still until you let go.

| Settings → App order | How the ring is arranged |
| --- | --- |
| **Smart** · default | After the previous app, favor destinations you repeatedly visit from the current app. Start with recency while learning. |
| **Most recent** | Follow the order in which you last used each app. |
| **Fixed positions** | Keep familiar directions between switches while the set of running apps stays the same. |

[See the three paths from Notes to Safari](Documentation/Ordering.md) · [Inspect the ranking code](Sources/OrbitCore/SwitchOrder.swift)

## Daily Landscape

<p align="center">
  <img src="Design/Proofs/Morning.png" width="31%" alt="Safari at 06:52, with peach light over misty hills">
  <img src="Design/Proofs/Dusk.png" width="31%" alt="Safari at 18:40, with a vermilion sun between two ridges">
  <img src="Design/Proofs/Midnight.png" width="31%" alt="Safari at 23:35, with a pale moon above blue hills">
</p>

The same hills at **06:52**, **18:40** and **23:35**. Your local date sets the landscape. The clock changes the light, and the selected icon lends a little of its color to the print. Follow the bright crescent to see where you’ll land.

[Explore the design studies](Design/README.md)

## Privacy and shortcuts

- Everything runs on your Mac. No account, telemetry, network requests, screen capture or location access.
- Smart order counts actual app switches in memory. Browsing and cancelling don’t count. Change the order mode or quit zOrbit to clear learned pairs.
- **⌥ Tab** works without Accessibility permission and leaves the system **⌘ Tab** shortcut alone. Window selection, ChatGPT sessions and the **⌘ Tab** override are independent options that share this permission. Window titles are read only when you open the list. Pause or quit zOrbit to restore the system switcher.

[What zOrbit reads and remembers](PRIVACY.md)

## Build from source

Use Xcode with Swift 6 on macOS. The app has no third-party runtime dependencies.

```sh
git clone https://github.com/z08-studio/zorbit.git
cd zorbit
make test
make run
```

[Contributing and packaging](CONTRIBUTING.md) · [Report a bug](https://github.com/z08-studio/zorbit/issues/new) · [Security](SECURITY.md)

[MIT License](LICENSE) · [Notices](NOTICE.md) · Made by [z08 studio](https://github.com/z08-studio)
