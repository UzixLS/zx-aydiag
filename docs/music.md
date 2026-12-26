# Music tests and TR-DOS files

[Start AYDiag](../README.md) · [Device settings](devices.md)

Open **Music test** for the selected device. The snapshot and tape contain one set of tracks. The disk version reads compatible files from the TR-DOS directory. Press **O/P** to move to the previous or next track, even after playback ends or a file fails to load. **Space** stops playback.

If you see **Disk error** while loading `boot.B`, check the disk and press **Enter** to retry. The [quick reference](quick-reference.txt) is on the disk as `README.TXT`. TR-DOS CAT shows it as `README.T`.

**Save your settings and data first.** MIDI playback sends System Reset to the synthesizer. Native General Sound playback resets the card and clears loaded modules and samples.

## Add tracks to a disk

Run [add_music.py](../tools/add_music.py) with Python 3 from the unpacked AYDiag directory. Use your own input filenames and a new output filename.

```sh
python tools/add_music.py build/main.trd build/custom.trd song.pt3 demo.mid sample.wav
```

Mount `build/custom.trd` and run `boot.B`. The original disk stays intact. The tool refuses to overwrite an existing output file.

| Target | Input | Disk extension | Maximum file size |
|---|---|---|---|
| One AY or YM | PT3 | `.PT3` | 16 KiB |
| TurboSound | Two PT3 parts with an `02TS` footer | `.TS` | 16 KiB |
| SAA1099 | Compiled E-Tracker, `.etc` or `.saa` | `.ETC` | 16 KiB |
| Beeper or Tape Out | [RTTTL](#rtttl) | `.RTT` | 16,383 bytes |
| Covox, SounDrive or General Sound | [Four-channel MOD](#mod-playback) | `.MOD` | 32 KiB |
| Covox or SounDrive | [Unsigned 8-bit PCM](#wav-playback) | `.WAV` | 32 KiB |
| MIDI OUT | [Standard MIDI File type 0](#midi) | `.MID` | 32 KiB |
| Turbo Sound FM | YM2203 FM writes from VGM or VGZ | `.VGY` | 32 KiB after conversion |
| SID | Single-chip PSID | `.SIR` | 32 KiB after conversion |
| OPL3 | YMF262 writes from VGM or VGZ | `.VG3` | 32 KiB after conversion |

The importer shortens names to eight characters, converts them to uppercase and adds suffixes such as `-2` to avoid collisions. It recognises a dual PT3 by its footer even if the filename ends in `.pt3`.

When using a disk editor, choose 8.3 filenames and raw files without tape or Hobeta headers. The standard TR-DOS catalogue displays only the first extension letter. AYDiag reads the full extension, so a generic `.C` file will not appear in a playlist. Keep a backup of the disk before editing it.

## MOD playback

In **Covox / SounDrive**, the Spectrum mixes four voices at a nominal 8 kHz per output. **GS Covox** also uses this mixer. In **General Sound**, the card plays the module itself.

| DAC profile | Output routing |
|---|---|
| Mono | All four voices share one output. |
| Stereo or Sprinter | A carries voices 1 and 4 on the left. B carries 2 and 3 on the right. |
| SounDrive | A and B carry voices 1 and 4 on the left. C and D carry 2 and 3 on the right. |

The letters above the voices show the physical outputs. In **Paso**, voice 2 joins on the second row. In **Toxic**, voice 3 comes in about nine seconds after the start. To isolate one output at a time, use [Scan](devices.md#covox-and-soundrive).

| Four outputs | Two outputs |
|---|---|
| ![Paso on SounDrive](paso.png) | ![Toxic on stereo Covox](stereo.png) |

### Choose a compatible module

Use a four-channel MOD with 31 sample slots and an `M.K.`, `M!K!` or `4CHN` signature. The Spectrum mixer supports up to 9,728 bytes of samples, finetune 0, periods 113–856 and sample loops at least 8 bytes long.

| Effect | Behaviour |
|---|---|
| `Bxx` | Jump forward. A jump to the same or an earlier position ends the pass. |
| `C00–C40` | Set volume. The mixer uses nine levels. |
| `D00` | Start the next position at row zero. |
| `F01–F1F` | Set ticks per row at 125 BPM. |

For native General Sound playback, use `--gs-mod` to accept larger sample sets, finetune and additional effects. The 32 KiB file limit still applies. Support depends on the GS firmware. These files also appear in the DAC menu, where the Spectrum mixer may reject them.

```sh
python tools/add_music.py --gs-mod build/main.trd build/gs.trd track.mod
```

## WAV playback

Export **unsigned 8-bit PCM at 4,000 or 8,000 Hz** with a standard 44-byte WAV header and no extra chunks. The header leaves 32,724 bytes for samples. These settings are for playback. [Sweep recordings](sweep.md) use higher resolution.

| Channels | Compatible outputs | Maximum length at 8 kHz |
|---|---|---|
| 1 | Any DAC profile, same sample on all outputs | 4.09 s |
| 2 | Stereo or Sprinter, interleaved left and right | 2.05 s |
| 4 | SounDrive, interleaved A, B, C, D | 1.02 s |

At 4 kHz the available time doubles. If the file does not appear, check its channel count against **Device**. Release any held keys to resume DAC playback.

## MIDI

Export a type 0 Standard MIDI File with one track and PPQN timing (1–32,767 ticks per quarter note). Convert type 1, type 2, RMI and SMPTE-timed files before importing. Multiple MIDI channels can share a single track.

The player handles tempo changes, running status and SysEx. Use trusted files because SysEx goes to the connected device. Dense passages can fall behind on a serial connection. Check the [MIDI interface and channel settings](devices.md#midi-out) if the display shows activity but the synth is silent.

## VGM, VGZ and PSID

The importer runs the [register converter](../tools/register_music.py) automatically. You can also import existing `.VGY`, `.SIR` and `.VG3` files directly.

```sh
python tools/add_music.py build/main.trd build/fm.trd dual.vgz organ.vgm
python -m pip install --target .deps py65==1.2.0
python tools/add_music.py --seconds 8 --subtune 2 build/fm.trd build/sid.trd theme.sid
```

- **VGM/VGZ** converts one pass of YM2203 FM or YMF262 writes. It skips YM2203 SSG writes. Mixed chip families, PCM data and unsupported commands cause an error.
- **PSID** requires `py65` and a single SID with a VBlank player and a play address. The default is the first 15 seconds of the file's designated starting tune. Use `--subtune` to select a tune by number, starting at 1. RSID, CIA timing and players that require a full C64 environment are unsupported.
- **File too large** means the converted stream exceeds 32 KiB. Shorten it with `--seconds`. This option also works with VGM/VGZ.
- **Too dense** means a 50 Hz frame needs more than 36 register writes, including bank changes. Choose a less demanding track. Initialisation allows up to 512 writes.

## RTTTL

Use one ringtone per file in `title:settings:notes` form. Settings and notes must be ASCII. Spaces, line breaks and letter case do not affect playback. Empty settings default to `d=4,o=6,b=63`.

Durations are 1, 2, 4, 8, 16 or 32. Octaves range from 0 to 7 and tempo from 25 to 1,023 BPM. Use `p` for a rest, `#` or `_` for a sharp, and a dot for a note one and a half times as long. The output is a square wave with 50% duty. The player ignores volume and style settings.

## Included tracks

Music belongs to the respective authors. The [project licence](../LICENSE) covers the AYDiag code.

| Files | Track and credits |
|---|---|
| `LYRAII8.PT3`, `LYRA8MIX.TS` | LyraII8 (1991) by Ziutek and LYRA II part 8 (2009), TurboSound mix by Voxel 3umf |
| `AGAIN.ETC` | Again (I love this one) |
| `GRAVITY.RTT`, `TOCCATA.RTT` | Gravity Falls and Toccata No. 24 in D minor |
| `PASO.MOD` | Pleasure_to_paso by Paso of Dytec |
| `TOXIC.MOD` | Criminal by Thread of Toxic Prelux |
| `BLUES2.MID`, `CANYON.MID` | Blues2 and Canyon from [ZX MIDI Player](https://github.com/UzixLS/zx-midiplayer) |
| `PRISM.VGY`, `ORBIT.SIR`, `RELAY.VG3` | Prism, Orbit and Relay, written for the AYDiag tests |
