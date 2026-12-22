# Janus

A fast, lightweight, native macOS default-browser gateway built for picking **Google Chrome profiles** when you click a link.

Named after the Roman god of doorways, thresholds, and transitions — every clicked link passes through Janus so you choose which face (Chrome profile) wears it.

## Features

- **Chrome profiles as first-class citizens:** Reads `~/Library/Application Support/Google/Chrome/Local State` directly, showing each profile's real Google avatar, Chrome accent ring, display name, account email, and recent-profile badge.
- **Zero Space-jumping:** Uses a borderless floating `NSPanel` (`canJoinAllSpaces` + `fullScreenAuxiliary`) on an `LSUIElement` menu bar app, so clicking a link inside a full-screen app opens the picker right where you are without switching Spaces.
- **Fast keyboard & mouse flow:**
  - `1`–`9` — open immediately in that profile
  - `↑` / `↓` / `Tab` + `Return` — navigate and open
  - Type letters — instant live filter by profile name or email
  - `⇧` + click / key — open in an **Incognito** window for that profile
  - `⌥` + click / key — open **and remember a rule** for that domain → profile
  - `⌘C` — copy the cleaned URL and dismiss
  - `Esc` — cancel and return focus to your previous app
- **Clean Chrome handoff:** Hands off `--profile-directory=<dir>` directly to a running Chrome instance with no duplicate Dock icon bounce.
- **Smart rules & overrides:**
  - Route by domain (`acme.dev`), wildcard (`github.com/myorg/*`), `/regex/`, or source app bundle ID (e.g. links clicked in Slack).
  - Hold `⌥` while clicking any link to force the picker even when a rule matches.
  - Menu bar **Quick Route Override** to temporarily send all links to one profile for 15 minutes, 1 hour, or until turned off.
- **URL tracking cleaner:** Optionally strips `utm_*`, `fbclid`, `gclid`, YouTube/Spotify `si`, etc.
- **Optional extras:** Toggle Chrome Beta/Dev/Canary channels and other installed macOS browsers in Settings.

## Requirements

- macOS 14.0 (Sonoma) or newer
- Xcode / Swift 6 toolchain (for building from source)

## Build & Install

```bash
git clone https://github.com/jsholmes/janus.git
cd janus
./scripts/install.sh
```

This compiles a release binary, bundles `/Applications/Janus.app` with an icon and `http`/`https` URL handlers, registers it with LaunchServices, and launches it in your menu bar.

Click the **Janus** arch icon in your menu bar → **Set Janus as Default Browser…** (or set it in *System Settings → Desktop & Dock → Default web browser*).

## Development

```bash
# Run unit tests
swift test

# Build dist/Janus.app without installing
./scripts/build-app.sh

# Preview the picker UI directly from the terminal
./dist/Janus.app/Contents/MacOS/Janus --preview
```

Settings are stored as human-readable JSON at:
`~/Library/Application Support/Janus/settings.json`

## License

MIT
