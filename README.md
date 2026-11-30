# DynamicNotch

Make your MacBook's notch actually useful. DynamicNotch turns the notch into a live system dashboard — music controls, fan speeds, CPU stats, audio visualization, and smart HUD replacements, all in the space that was doing nothing.

---

## Features

- **Dynamic notch sizing** — expands and contracts based on what's happening on screen
- **Responsive spectrogram** — real-time audio visualizer driven by live capture
- **Fan & thermal monitoring** — live fan speed and CPU temperature, with a custom fan curve editor
- **CPU usage** — at a glance, always visible
- **Caffeine** — prevent sleep directly from the notch
- **Custom system HUDs** — replaces macOS volume, brightness, and keyboard backlight overlays
- **Music playback** — album art, controls, and now-playing info
- **Calendar & Reminders** — upcoming events in the notch
- **File shelf** — drag files in, AirDrop them out
- **Downloads** — track in-progress browser downloads from the notch
- **Mirror** — quick webcam view
- **Battery indicator** — charging status and percentage
- **Gesture controls** — swipe to open/close
- **Extensions** — describe a small automation in plain English (e.g. turn Caffeine on when Xcode is frontmost) and DynamicNotch runs it every time, no code required
- **AI Usage** — tracks your Claude and ChatGPT usage and surfaces an alert in the notch as you approach your limit
- **Liquid Glass notch** — an optional Liquid Glass background for the expanded notch: solid black around the camera, melting into glass toward the bottom (macOS 26 or later; turn it on in Appearance settings)

---

## Requirements

- macOS **15 Sequoia** or later
- Any Mac — DynamicNotch draws its own custom notch, so a physical notch display isn't required

---

## Versioning

DynamicNotch's version number tracks the macOS version it's built and optimised for, not an independent app version:

- **Major** (`27` in `27.1.2`) — the macOS major version the release targets (e.g. macOS 27). This only changes when Apple ships a new macOS major version.
- **Minor** (`.1`) — a new feature has landed.
- **Patch** (`.2`) — a bug fix for the current minor.

For example, `27.1` means "the first feature release built and optimised for macOS 27." The patch level is only shown when a patch actually exists.

Because the minimum deployment target is macOS 15, **any version still runs on macOS 15 and up** — a release numbered `27.5` isn't macOS-27-only, it's just built and tuned against macOS 27, while remaining fully compatible with older supported macOS versions down to 15.

---

## Installation

### Option 1: Download and Install Manually

1. Download the latest **DynamicNotch.dmg** from the [Releases](https://github.com/Hitjack007/DynamicNotch/releases/latest) page
2. Open the DMG and drag **DynamicNotch** to your Applications folder
3. Open the app — your notch is now alive. DynamicNotch is signed with a Developer ID certificate and notarized by Apple, so macOS should open it without a warning. If macOS still says it can't check the app for malicious software, either open **System Settings → Privacy & Security** and click **Open Anyway**, or run this once in Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/DynamicNotch.app
   ```

> **Updating from a version before 27.5.4:** the app is now signed with a new certificate, which macOS treats as a different app. On first launch DynamicNotch resets its permissions and walks you through granting them again.

### Option 2: Install via Homebrew

You can also install using [Homebrew](https://brew.sh). The Homebrew installation also clears the quarantine flag automatically, so the fallback above is never needed.

```bash
brew install --cask hitjack007/dynamicnotch/dynamicnotch
```

---

## Building from Source

For developers who want to build it themselves:

### Prerequisites
- macOS 15 or later
- Xcode 26 or later

### Steps

```bash
git clone https://github.com/Hitjack007/DynamicNotch.git
cd DynamicNotch
open dynamicNotch.xcodeproj
```

In Xcode, set your own development team under **Signing & Capabilities** for both `DynamicNotch` and `DynamicNotchXPCHelper`, then press **Cmd + R**.

---

## Contributing

Contributions are welcome — code, documentation, bug reports, feature requests, translations.

Two documents to read before you start:

- **[CONTRIBUTING.md](./CONTRIBUTING.md)** — how to set up, branch, commit, and open a pull request
- **[AI_AGENTS.md](./AI_AGENTS.md)** — the AI agent policy. AI-assisted contributions are accepted, with requirements around disclosure, testing, and which parts of the codebase agents may touch

If you are using a coding agent, read both. If your agent reads files on its own, point it at [AGENTS.md](./AGENTS.md).

Security issues go through [SECURITY.md](./SECURITY.md) rather than the public issue tracker.

---

## Maintainers

- [Mark Greene](https://github.com/Hitjack007)
- [Aliaskar Abdualiyev](https://github.com/aliaskar-rockeater)

---

## Contributors

Thanks to everyone who's contributed code to DynamicNotch:

---

## Credits

DynamicNotch is a fork of [boring.notch](https://github.com/TheBoredTeam/boring.notch) by [TheBoredTeam](https://github.com/TheBoredTeam). Their work is the foundation of everything here.

Notable upstream projects:
- **[MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)** — Now Playing support for macOS 15.4+
- **[NotchDrop](https://github.com/Lakr233/NotchDrop)** — basis for the Shelf feature

---

## License

GNU General Public License v3.0

Copyright © 2024 TheBoredTeam  
Copyright © 2025 Mark Greene

See [LICENSE](./LICENSE) for the full text.
