# Mic Mutter

**English** · [Українська](README.uk.md)

A tiny macOS menu bar app that mutes your microphone for **every app at once** with one shortcut.

<p align="center">
  <img src="docs/hud-muted.png" width="260" alt="Microphone Muted indicator">
  <img src="docs/hud-on.png" width="260" alt="Microphone On indicator">
</p>
<p align="center">
  <img src="docs/menu.png" width="340" alt="Mic Mutter menu">
</p>

- **One shortcut or click** mutes all physical microphones: built-in, USB, Bluetooth. The shortcut is ⌃⌥M by default and you can change it to any combination you like.
- **Stays muted.** If Zoom, Teams or anything else unmutes the mic or raises its volume, Mic Mutter mutes it again right away.
- **New devices too.** Headphones connected while muted get muted as well.
- **Push-to-talk.** Hold the shortcut or the menu bar icon to talk; release to mute again. Can be turned off.
- **On-screen indicator** shows the new state, and **warns** if a microphone could not be muted.
- **Restores exactly** the mute and volume levels each mic had before.
- **Lightweight.** Native Swift, no dependencies, ~400 KB, 0% CPU when idle. No Accessibility or Input Monitoring permissions.

Requires macOS 13 or later, Apple Silicon or Intel.

## Install

Download `MicMutter.zip` from [Releases](../../releases), unzip it and move `MicMutter.app` to Applications.

The app is not notarized by Apple, so macOS blocks it on first launch. Open **System Settings → Privacy & Security** and click **Open Anyway**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/MicMutter.app
```

## Usage

Mic Mutter lives in the menu bar as a microphone icon <img src="docs/menubar-icon.png" height="22" alt="menu bar icon" align="absmiddle">.

| Action | Result |
|---|---|
| Press the shortcut (⌃⌥M by default) or click the icon | Mute / unmute |
| Hold the shortcut or the icon | Push-to-talk (or push-to-mute when unmuted) |
| Right-click the icon | Menu: change shortcut, push-to-talk on/off, launch at login |

**Changing the shortcut:** right-click the icon → **Change Shortcut…** and press the new combination. It needs ⌃, ⌥ or ⌘ plus a key, or an F-key on its own.

## Build from source

Needs the Xcode Command Line Tools (`xcode-select --install`).

```bash
bash build.sh            # build/MicMutter.app
bash build.sh install    # build, copy to /Applications and launch
bash build.sh dist       # build/MicMutter.zip to share
```

## How it works

Mic Mutter sets the CoreAudio mute property on every physical input device, or sets the input volume to 0 when a device has no mute control. It listens for changes to those properties and to the device list, so it reacts instantly instead of polling. Virtual devices such as Microsoft Teams Audio are skipped because they take their sound from a physical mic. The global shortcut uses Carbon `RegisterEventHotKey`, which needs no special permissions.

## Why isn't it notarized?

Notarization needs a paid Apple Developer account ($99 a year), and Mic Mutter is a free hobby project, so the release is only ad-hoc signed. That is why macOS asks you to confirm the first launch.

If you'd rather not trust a downloaded binary, the whole app is about 800 lines of Swift with no dependencies. Read it and build it yourself with `bash build.sh install`: an app you build on your own Mac opens without any warning. The SHA-256 of the release zip is listed in the release notes.

## License

[MIT](LICENSE)
