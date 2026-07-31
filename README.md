# solidtime-menubar

[![standard-readme compliant](https://img.shields.io/badge/readme%20style-standard-brightgreen.svg?style=flat-square)](https://github.com/RichardLitt/standard-readme)

> A minimal macOS menu bar timer for solidtime.

Start and stop your solidtime timer from the menu bar, see the running clock without opening
anything, and check today's and this week's totals at a glance.

## Table of Contents

- [Background](#background)
- [Install](#install)
- [Usage](#usage)
- [How it works](#how-it-works)
- [Development](#development)
- [Maintainers](#maintainers)
- [License](#license)

## Background

[solidtime](https://www.solidtime.io) is a good time tracker with no macOS client. Checking whether
the timer is running should not require a browser tab. This is the smallest thing that fixes that:
one menu bar item, a clock, and a list of projects to start on.

It is a companion to [solidtime-cli](https://github.com/zeriaxdev/solidtime-cli), which it shells
out to rather than reimplementing the API a second time in Swift.

## Install

Requires [solidtime-cli](https://github.com/zeriaxdev/solidtime-cli), configured and working:

```sh
brew install zeriaxdev/tap/solidtime
solidtime config init      # then add your API token
solidtime status           # should print something rather than an error
```

Then build and install the app:

```sh
git clone https://github.com/zeriaxdev/solidtime-menubar.git
cd solidtime-menubar
make install               # builds Solidtime.app and copies it to /Applications
open /Applications/Solidtime.app
```

Requires macOS 14 or newer and a Swift 6 toolchain (Xcode 16+).

To launch it at login: System Settings → General → Login Items → add `Solidtime.app`.

## Usage

The menu bar shows a timer glyph, filled with a running clock next to it while tracking, plain when
idle. Click it for the dropdown:

- **Tracker row** — type what you are working on and press Enter, or hit the play button. Shows the
  current project, a billable toggle and a live clock.
- **Today / This week** — tracked hours and billable amounts.
- **Projects** — pick one to arm the next entry. While a timer runs, picking switches to it and
  closes the old entry, so no time is lost or double-counted.
- **Refresh** ⌘R, **Open solidtime** ⌘O, **Quit** ⌘Q.

## How it works

The app runs `solidtime snapshot`, which returns the timer state, projects and today/week totals as
one JSON document with its API calls issued concurrently. That means:

- One implementation of the solidtime API, in the CLI, rather than two.
- Configuration and your API token live in `~/.config/solidtime/config.toml` only. This app stores
  no credentials.
- A GUI app does not inherit your shell's `PATH`, so the binary is looked up in
  `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin` and `~/go/bin`. Override it with:

  ```sh
  defaults write dev.zeriax.solidtime-menubar solidtimeBinaryPath /path/to/solidtime
  ```

The visible clock is derived from the running entry's start timestamp rather than stored, so it
cannot drift, and it only ticks while the menu is open. The API is polled every 90 seconds and
whenever the menu opens. Starting and stopping update the UI immediately and reconcile afterwards.

The menu itself is a real `NSMenu`, so highlight, materials, keyboard navigation and dismissal are
the system's rather than an imitation. Only the tracker row is a custom view, because a menu cannot
host a text field.

## Development

```sh
swift build          # compile
make app             # assemble Solidtime.app
make run             # build and launch
```

SwiftPM cannot emit an app bundle, so `make app` assembles one around the built executable. The
`LSUIElement` key in `Info.plist` is what keeps it out of the Dock and the app switcher.

## Maintainers

[@zeriaxdev](https://github.com/zeriaxdev)

## License

[MIT](LICENSE) © zeriaxdev
