# Mterm

Mterm is a macOS terminal emulator written in Swift with AppKit. It uses [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) for terminal emulation and runs your login shell in a translucent window with a custom tab bar in the title bar.

## Features

- Multiple windows, each with tabs. Tab titles come from the title the program sets, or else the name of the foreground process.
- A colored dot per tab shows its state: working (recent output), unseen output in a background tab, or idle.
- Two themes, Dark and Xcode Light, and adjustable window opacity (20% to 100%).
- Font family, style and size chosen in Settings. The default is Fira Code Retina at 17 pt. Fira Code is not bundled and must be installed separately; if it is missing, Mterm falls back to Fira Code Regular and then to the system monospaced font.
- Pasting or dropping files inserts their shell-escaped paths. This also covers files copied in Finder.
- Programs cannot read or write the clipboard through escape sequences (OSC 52 and the Kitty clipboard protocol are refused). Copy and paste by the user work normally.
- The cursor never blinks, to avoid constant redraws of the translucent window.
- The shell is started as a login shell from `$SHELL` (`/bin/zsh` if unset), with `TERM=xterm-256color` and `TERM_PROGRAM=Mterm`.

## Requirements

- macOS 13 or later.
- Swift 5.9 or later (Xcode or the Xcode Command Line Tools). SwiftPM fetches SwiftTerm 1.2.0 or newer on first build, so network access is needed once.
- Optional: the Fira Code font.

## Build and install

```sh
./build.sh
```

The script builds a release binary with `swift build -c release`, generates the app icon from `tools/icon.swift` (using `iconutil`), writes `Info.plist`, signs the bundle ad hoc and installs it as `~/Applications/Mterm.app`. An existing copy at that path is replaced.

## Run

```sh
open ~/Applications/Mterm.app
```

## Keys

| Key | Action |
| --- | --- |
| ⌘N | New window |
| ⌘T | New tab |
| ⌘W | Close tab (closes the window when used on Settings) |
| ⌘1 to ⌘9 | Select tab 1 to 9 |
| ⇧⌘] / ⇧⌘[ | Next / previous tab |
| ⌘I | Choose files and insert their paths |
| ⌘+ / ⌘- / ⌘0 | Bigger / smaller / default font size |
| ⌃⌘F | Toggle full screen |
| ⌘, | Settings |
| ⌘C / ⌘V / ⌘A | Copy / paste / select all |
| ⌘M, ⌘H, ⌘Q | Minimize, hide, quit |

The tab bar also has a close button on each tab and a + button for a new tab. The strip before the + button drags the window.

## Settings and storage

Settings are stored in the app's user defaults (`com.marcel.marcelterm`): font name and size, theme, opacity and the directory new tabs start in. There is no config file. The start directory defaults to the home directory (`~`). New tabs open in the configured start directory, or in the home directory if that directory does not exist.

## Layout

- `Sources/Mterm/` application code.
- `tools/icon.swift` draws the app icon.
- `build.sh` builds and installs the app.

## License

MIT. See [LICENSE](LICENSE).
