<div align="center">

<img src="docs/hero.png" alt="DJIFlow — press the link button on a DJI Mic Mini to dictate with Wispr Flow" width="100%">

# DJIFlow

**Use the link button on a DJI Mic Mini as a remote for Wispr Flow.**
Press once to start dictating and press again to stop. The text is pasted and sent for you.
It's a single Swift file with no dependencies and no menu-bar icon.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)](#requirements)
[![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](src/djiflow.swift)
[![Dependencies](https://img.shields.io/badge/dependencies-0-brightgreen.svg)](#how-it-works)

[What you get](#-what-you-get) · [Quick start](#-quick-start) · [Configuration](#%EF%B8%8F-configuration) · [How it works](#how-it-works) · [Other mics](#-other-mics-and-buttons)

</div>

## ✨ What you get

| Feature | What it does |
|---|---|
| 🎙️ **Mic button → dictation** | The transmitter's link button starts and stops Wispr Flow's hands-free mode. You can be away from the keyboard. |
| 🎯 **Jumps to your app** | Before it starts listening, it brings the app you choose to the front, for example Discord, Slack or your terminal. |
| ↵ **Sends for you** | After you stop, it waits until Wispr Flow has pasted the text, then presses Return. |
| 🐢 **Patient with long takes** | It waits up to 60 s for a long transcription to finish. It watches two signals: the clipboard and Wispr Flow's own history. |
| 🔔 **You can hear it** | A *Glass* chime plays when listening starts and a *Sent* swoosh plays when you stop. The start chime plays before the mic opens, so it doesn't end up in your text. |
| 🔇 **Volume stays put** | The button normally sends "volume up". DJIFlow catches that press so your Mac's volume doesn't change. |
| 🛡️ **Safe double-presses** | If you press again while Wispr Flow is still transcribing, the press is ignored. It never starts a new take or drops the Return. |
| 🚀 **Starts at login** | It runs as a LaunchAgent with no Dock or menu-bar icon. If it crashes, macOS starts it again. |

## 🤔 Why not just…

| Option | Good for | Why DJIFlow instead |
|---|---|---|
| Hold **Fn** on the keyboard | Dictating while you sit at the Mac | You have to be at the keyboard. DJIFlow works from wherever the mic's radio reaches. |
| Karabiner-Elements / BetterTouchTool | General key remapping | They can remap "volume up", but they don't wait for the transcription before pressing Return. If you already use them, use them for the remap. |
| A Stream Deck or foot pedal | Many buttons, desk setups | It's extra hardware. DJIFlow uses the mic that's already clipped to your shirt. |

## 🚀 Quick start

### Requirements

- macOS 14 or later, with the Xcode Command Line Tools installed (`xcode-select --install`) for `swiftc`
- [Wispr Flow](https://wisprflow.ai) with its default **hands-free shortcut, `Fn + Space`**
- A DJI Mic Mini receiver plugged into the Mac by USB-C, paired with one or two transmitters

### Install

```bash
git clone https://github.com/tlejay/djiflow.git && cd djiflow

# Optional but recommended: a local signing identity, so macOS keeps the
# Accessibility permission when you rebuild (otherwise you re-grant after every build).
./scripts/make-signing-cert.sh

# Build, install to ~/Applications/DJIFlow.app, and start at login.
# DJIFLOW_APP = the app to focus before dictating (bundle id or name). Leave it out to type into whatever is in front.
DJIFLOW_APP=com.hnc.Discord ./install.sh
```

The first run opens **System Settings → Privacy & Security → Accessibility**. Turn on **DJIFlow**, then restart it:

```bash
launchctl kickstart -k gui/$(id -u)/com.madebytle.djiflow
```

You're ready when `~/Library/Logs/djiflow.log` shows `Accessibility trusted: true`. Press the link button and talk, then press it again.

Run `./install.sh` again after you change the code. It keeps your `DJIFLOW_APP`. To remove everything, run `./uninstall.sh`.

## ⚙️ Configuration

DJIFlow reads all of its settings from environment variables. `install.sh` writes `DJIFLOW_APP` into the LaunchAgent. To set any of the others, add them under `EnvironmentVariables` in `~/Library/LaunchAgents/com.madebytle.djiflow.plist`, then run `launchctl kickstart -k gui/$(id -u)/com.madebytle.djiflow`.

| Variable | Default | Meaning |
|---|---|---|
| `DJIFLOW_APP` | *(empty)* | Bundle id or app name to bring to the front before dictating. If empty, text goes to the app that's in front. |
| `DJIFLOW_ENTER` | `1` | `0` pastes only and skips Return |
| `DJIFLOW_ENTER_DELAY` | `0.6` | Seconds to wait after the paste before pressing Return |
| `DJIFLOW_BUSY_SOUND` | `Tink` | Sound when a press is ignored because Wispr is still transcribing (`""` = silent) |
| `DJIFLOW_NOPERM_SOUND` | `Basso` | Sound (twice) when Accessibility permission is missing |
| `DJIFLOW_START_DELAY` | `0.3` | Seconds between the start sound and the Wispr shortcut (keeps the beep out of the transcript) |
| `DJIFLOW_PASTE_TIMEOUT` | `60` | Maximum seconds to wait for Wispr Flow to finish. If it runs out, Return is skipped. |
| `DJIFLOW_SOUND` | `Glass` | Start sound: a name from `/System/Library/Sounds` or an absolute file path. Empty means silent. |
| `DJIFLOW_STOP_SOUND` | `…/SystemSounds/system/SentMessage.caf` | Stop sound, in the same format |
| `DJIFLOW_SEIZE` | `1` | `0` lets the "volume up" through to macOS as well |

> ⚠️ When `DJIFLOW_ENTER=1`, the Return is sent to whatever app is in front. In a chat app, that sends the message. If you want to read the text before sending, set `DJIFLOW_ENTER=0`.

## How it works

```
DJI Mic Mini TX ──radio──▶ USB receiver ──HID "Volume Up"──▶ djiflow
                                                             │
     press 1 ─ play Glass ─ open -b <app> ─ ⌨ Fn+Space ──────┤ Wispr Flow starts listening
     press 2 ─ ⌨ Fn+Space ─ play Sent ───────────────────────┤ Wispr Flow transcribes + pastes
             └ wait for clipboard change OR Wispr history row = "formatted" ─ ⌨ Return
```

- The receiver shows up on the Mac as a USB audio device and an **HID device** (`VID 0x2ca3 / PID 0x4011`). The **link** button on a transmitter sends a Consumer-page **Volume Up** (`0x0C / 0xE9`).
- DJIFlow opens that HID device in **seize** mode through `IOHIDManager`, so only DJIFlow receives the press. Then it sends Wispr Flow's hands-free shortcut with `CGEvent`.
- macOS 14 and later ignores `NSRunningApplication.activate()` when it's called from a background agent. So DJIFlow switches apps with `/usr/bin/open -b`, the same way a click in the Dock does.
- To tell when the text is ready, DJIFlow watches `NSPasteboard.changeCount` and also reads `~/Library/Application Support/Wispr Flow/flow.sqlite` (table `History`). It opens that database read-only and only looks for a new row whose status is `formatted`.

### Limitations, honestly

- **Double-press doesn't work.** When the link button is pressed quickly twice, the receiver sends only one event. So DJIFlow uses one press to start and one press to stop.
- **Both transmitters act the same.** They send the same HID usage, so DJIFlow can't tell them apart.
- **The Wispr Flow details may change.** DJIFlow depends on the `Fn + Space` shortcut and on the Wispr Flow history database, and neither is a public API. If an update changes them, it falls back to watching the clipboard only.
- Tested only on a **DJI Mic Mini** with macOS 26 and Swift 6.2.

## 🔌 Other mics and buttons

Other DJI receivers, and other USB devices with buttons, might work if they send a HID event. To check, run the included sniffer and press your buttons:

```bash
swiftc -O src/hid-sniff.swift -o build/hid-sniff && ./build/hid-sniff
# 1796542467.111 VALUE page=0xc usage=0xe9 value=1
```

Change the vendor id in `src/hid-sniff.swift` to match your device. Then put your device's VID/PID and usage into the `IOHIDManagerSetDeviceMatching` call and the value callback in `src/djiflow.swift`. Pull requests that add other devices are welcome.

## Project layout

```
src/djiflow.swift            the whole app (~160 lines)
src/hid-sniff.swift          prints every HID event from a device, to find your button
install.sh / uninstall.sh    build → ~/Applications/DJIFlow.app → LaunchAgent
scripts/make-signing-cert.sh one-time self-signed identity so Accessibility survives rebuilds
```

## Contributing

Issues and PRs are welcome, especially ones that add support for other mics or other dictation apps.

## License

[MIT](LICENSE)

<div align="center">

If DJIFlow saves you a trip to the keyboard, a ⭐ helps other people find it.

</div>
