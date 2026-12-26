# AYDiag for the ZX Spectrum 128K

AYDiag helps you find missing channels, swapped stereo outputs and intermittent bus faults on a ZX Spectrum 128K. Check registers, listen to individual outputs, play test tracks or generate signals for a meter or oscilloscope.

| TurboSound auto test | SounDrive signal generator |
|---|---|
| ![Two sound chips pass the register checks](docs/night.png) | ![A 1 kHz sine wave on all four outputs](docs/signal.png) |

## Start AYDiag

Download `AYDiag.zip` from [Releases](https://github.com/UzixLS/aydiag/releases) or get the [nightly build](https://github.com/UzixLS/aydiag/releases/download/nightly/AYDiag.zip). Unpack the archive and choose one image. Use a 128K machine with the 48K BASIC ROM available. In an emulator, enable the sound hardware you want to test.

| Image | How to start | Music |
|---|---|---|
| `build/main.sna` | Open the snapshot in a 128K emulator. | Built in |
| `build/main.tap` | Load the tape with Tape Loader. | Built in |
| `build/main.trd` | Mount the disk in TR-DOS and run `boot.B`. | Select tracks on disk or [add your own](docs/music.md). |

## Run your first test

1. **Turn the volume down.** Open **AY / YM / TurboSound**. If the board has two chips, set **Device** to **TURBOSOUND** so AYDiag checks both.
2. Run **Auto test**. A `+` means the register passed, `!` marks a mismatch and `-` means the check was skipped. **NO READBACK** means AYDiag could not verify the chip's response.
3. Press **Space**, then start **Sound test**. Listen for left, right and centre in that order. If the order is wrong, check the **Stereo** setting against the board's ABC or ACB wiring.

For other devices, check **Device** and **Ports** first. Save samples and modules before [General Sound](docs/devices.md#general-sound) playback, **Data bus test** or **RAM test**. They clear the card’s memory. **MIDI OUT → Music test** resets the synthesizer. [Read the precautions](docs/devices.md#before-you-start) before testing connected hardware.

## Controls

| Key | Action |
|---|---|
| **Q / A** | Move up or down. |
| **O / P** | Change a value, turn a menu page or select a disk track. |
| **Enter** | Open a menu, cycle a setting or start a test. |
| **Space** | Stop the test or go back. |

Every device starts with **Music test**, **Sound test** and **Piano**. On the [piano](docs/devices.md#piano), use **A S D F G H J K** and **W E T Y U** to play. For a frequency sweep, open **Signal generator → Sweep**.

## Choose a test

| What you want to check | Where to go |
|---|---|
| A missing chip or an intermittent connection | [AY-3-891x, YM2149 and TurboSound](docs/devices.md#ay-ym-and-turbosound) |
| The internal speaker or tape output | [Beeper and Tape Out](docs/devices.md#beeper-and-tape-out) |
| Mono, stereo or four independent DAC outputs | [Covox and SounDrive](docs/devices.md#covox-and-soundrive) |
| Stereo levels on six channels | [SAA1099](docs/devices.md#saa1099) |
| An external synthesizer or MIDI interface | [MIDI OUT](docs/devices.md#midi-out) |
| Timers, oscillators, filters or FM voices | [Turbo Sound FM](docs/devices.md#turbo-sound-fm), [SID](docs/devices.md#sid), [OPL3](docs/devices.md#opl3) |
| Card memory, data transfers or native MOD playback | [General Sound](docs/devices.md#general-sound) |
| Frequency response | [Run a sweep and plot a recording](docs/sweep.md) |

[Quick reference](docs/quick-reference.txt) · [Build from source](docs/build.md) · [Code credits](docs/build.md#credits) · [Music credits](docs/music.md#included-tracks) · [GNU GPL v3](LICENSE)
