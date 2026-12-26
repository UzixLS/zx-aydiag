# Testing sound hardware

[Start AYDiag](../README.md) · [Music files](music.md) · [Frequency sweeps](sweep.md)

## Before you start

Turn the volume down. Register tests can produce clicks. Select **Device** with **Enter** and check **Ports** against your board. Changing the selection updates the display without writing to the sound ports. Opening a register editor can initialise the device immediately.

| Test | What to do first |
|---|---|
| General Sound **Music test**, **Sound test**, **Piano**, **Signal generator** playback, **Data bus test** or **RAM test** | Save any samples and modules you need. These tests reset the card and clear loaded data. |
| MIDI OUT **Music test** | Save your synth settings. Every track starts with MIDI System Reset, and the player forwards SysEx messages. Use trusted files. |
| **AY8930 probe → RESET ONCE** | Disconnect sensitive peripherals. Switching banks clears the chip registers, including the port settings. The probe is off by default. |
| AY **Register editor** | Check what is connected to the I/O ports before changing R7 bits 6–7, RE or RF. Port A may drive RS-232 or MIDI. |

## Controls

| Action | Keyboard | Cursor keys | Sinclair |
|---|---|---|---|
| Up / down | Q / A | Caps Shift + 7 / 6 | 9 / 8 |
| Left / right | O / P | Caps Shift + 5 / 8 | 6 / 7 |
| Select | Enter | Enter | 0 |
| Back | Space | Caps Shift + Space or Caps Shift + 0 | M |

Use **O/P** to turn a menu page, change the selected field in an editor or switch tracks on disk. Set **Repeat** to **ON** to run a test until you press **Space**. Use **Theme** to switch between DAY and NIGHT. Settings last until you restart. **Exit** resets the Spectrum.

### Piano

All nine devices use the same keyboard. **A S D F G H J K** play the white keys from C to C, and **W E T Y U** play the black keys. The first octave starts at C4. **H** plays A4 (440 Hz). Use **O/P** to change octave, **Enter** to silence all voices and **Space** to return. Release held keys before playing again after an octave change or panic.

Hold keys for chords. If all voices are busy, a new key takes the oldest voice. Release the new key to hear the earlier one again. On a Spectrum keyboard, some combinations of keys can trigger extra notes.

| Device | Simultaneous notes |
|---|---:|
| Beeper or Tape Out | 1 |
| Covox or SounDrive | 1 per physical output |
| AY / YM or SID | 3 |
| General Sound | 4 |
| TurboSound, Turbo Sound FM or SAA1099 | 6 |
| OPL3 (two-operator mode) or MIDI OUT | Up to 13 |

### Register editor

1. Use **Q/A** to select a register. On Turbo Sound FM, SID and OPL3, use **O/P** on **Bank** to move through groups of 12 registers. On AY, select the PSG on the top row.
2. **O/P** changes the value immediately. Press **Enter** twice to switch the step between `#01` and `#10`.
3. For an exact byte, press **Enter** and enter two hexadecimal digits. The second digit commits the write. **Q** cancels a partial entry. **Space** stops output and exits.

On AY/YM compare **Set** with **Read** and **Bits**. On a **WRITE ONLY** interface the display shows the last byte sent. Use a listening test or a meter to confirm the result.

## AY, YM and TurboSound

Use **AUTO** to explore an unknown board. Use **SINGLE** for one sound chip and **TURBOSOUND** when you expect two. A single chip and a faulty chip selector can both give **SINGLE / SHARED**. The interface uses `#FFFD` for selection and reads, `#BFFD` for writes, and `#FF` / `#FE` to select PSG 1 / 2.

### Read an auto test report

**Auto test** checks configuration, register bits, addressing and, for two chips, independent selection. Columns `0–D` are hexadecimal register numbers. A `+` means pass, `!` means a mismatch and `-` means untested. **FIRST ERROR** records the chip, register, expected byte (**EXP**), observed byte (**READ**) and differing bits (**XOR**).

| Symptom | Next check |
|---|---|
| A register fails on specific values | Run **Register test** to check each implemented bit with fixed patterns and walking ones and zeros. |
| Changing one register affects another | Run **Address test**. It changes one register at a time and checks the others. |
| Both chips play the same part | Run **TurboSound test**. It writes opposite patterns to the two chips in both orders. |
| **NO READBACK** | Check port decoding and chip selection. A write-only board may still produce sound. Select the expected device manually. |
| Digital tests pass but the audio is wrong | Run **Sound test** and compare the indicated side with the speaker you hear. |

Automatic checks preserve the port direction bits in R7 and skip RE/RF. If the initial read checks fail, AYDiag may leave the mixer untouched. For a write-only board, check the peripheral wiring before setting the mixer manually.

### Identify a chip

In **Configuration**, **RA** is the result of writing `#FF` to channel C's volume register. **R1=1F** and **R1=FF** show the immediate read, then the read after selecting another register and returning. Typical AY-3-891x values are `1F` for RA and `0F/0F` for both R1 tests. YM2149 chips can return upper bits immediately after a write.

**Family** describes register behaviour. The test cannot distinguish an AY-3-8910, 8912 and 8913. **UNKNOWN** means inconsistent results. Treat **AVR-AY?** and **KC89C72?** as hints. An undriven bus can also return `#FF`.

For an AY8930, read the [reset warning](#before-you-start), select **AY8930 probe → RESET ONCE**, then run **Configuration**. The probe checks whether register R0 holds separate values in the two banks and returns to compatibility mode. **Auto test** leaves this probe off. **Repeat** does not rearm it.

### Find an intermittent fault

Select **Data bus test** and enable **Repeat**. The test writes fixed patterns and then random values to R0, R2, R4, RB and RC. It reads each byte twice. The columns run from D7 on the left to D0 on the right.

**Green** means no error on that line since the test started. **Red** appears on a mismatch and stays until the next complete pass without that error. **Yellow** means the last pass was clean on that line, but an earlier pass failed. A manual restart clears the history.

| Display | Interpretation |
|---|---|
| `0` or `1` | The line always returned that level on failures. Check the indicated pin, socket and trace. If all lines agree, check chip selection and read access first. |
| `!` | Both levels appeared, but some reads were wrong. Check for an intermittent connection or an addressing fault. |
| **Retry XOR** | Each set bit changed between two reads of the same write. Identical wrong reads can also result from a failed write. |
| **Errors** | Counts individual failed reads. **FIRST ERROR** keeps the first failure across repeated passes. |

In this example, `FF` came back as `F7`. The difference is `08`, so start with D3. A zero **Retry XOR** means the two reads agreed.

![Both PSGs report D3 stuck low](bus.png)

### Check stereo and pitch

Set **Stereo** to match the board. The test plays A, C, B for **ABC** wiring and A, B, C for **ACB** wiring. Both should sound left, right, then centre. **Sound test** also exercises noise, the envelope, volume steps and a frequency sweep. **Channel comparison** alternates the same tone between the two chips.

In **Signal generator**, choose the PSG, channel, mixer and volume. A nonzero tone period gives a frequency of `PSG clock / (16 × period)`. Turning on the envelope gives it control of volume. In **Music test**, compare the level bars on each PSG with what you hear.

| Tone period and mixer | Two independent PT3 parts |
|---|---|
| ![AY tone controls](ay.png) | ![TurboSound channel levels](music.png) |

## Beeper and Tape Out

Choose [Beeper or Tape Out](ula.png) under **Device**. **Sound test** plays 16 tones from 80 to 2,500 Hz. **Signal generator** lets you set the pulse frequency and duty cycle. Some boards couple EAR and MIC, so both outputs may carry the signal.

The editor changes only the selected bit of `#FE` and keeps the border colour. Enter `10` for Beeper high, `08` for Tape Out high or `00` to clear the selected bit. **Music test** plays [RTTTL](music.md#rtttl).

## Covox and SounDrive

Choose the [DAC profile](dac.png) that matches the board. **Ports** lists the low bytes in output order. The high byte is `#FF`. Check for overlapping ports on boards with partial address decoding.

| Device | Port low bytes in hexadecimal |
|---|---|
| Pentagon/ATM | `FB` |
| Scorpion | `DD` |
| GS Covox | `B3` data, `BB` command and status |
| SpecDrum | `DF` |
| Stereo | `0F 4F` |
| Sprinter | `FB 4F` |
| SD Mode 1 | `0F 1F 4F 5F` |
| SD Mode 2 | `F1 F3 F9 FB` |

**Sound test** plays a 440 Hz tone followed by 1,000 Hz for half a second each on every physical output. Check the indicated channel against your speakers. All outputs return to code 128 on exit.

To trace the wiring, open **Signal generator**, select the outputs under **Channels**, turn **Scan** on and press **Enter**. Each selected output plays for about a second. Stereo drives A on the left and B on the right. SounDrive drives A/B on the left and C/D on the right.

Use **SINE**, **TRIANGLE**, **SAW** or **SQUARE** from 1 to 5,000 Hz. **SQUARE** also has a duty setting of 1–99%. High amplitude combined with a large offset can clip the signal. **NOISE** generates pseudorandom samples. **DC** holds a code between 0 and 255. **BIT WALK** steps through one bit at a time. Use a low frequency to see each step.

The [register editor](reg-dac.png) lets you change one output while watching the others. Entering and leaving the editor sets all outputs to `#80`. **Music test** uses all outputs regardless of the generator's channel mask. See [MOD routing and WAV formats](music.md#mod-playback).

**GS Covox** streams mono samples from the Spectrum. **GS no ACK** means the card did not acknowledge the mode command in time. Output continues for simple DACs on port `#B3`. For native playback on the card, choose [General Sound](#general-sound).

## SAA1099

Select the connection manually. The SAA1099 has write-only registers. A wrong **TSFM Pro** selection can send writes to the AY.

| Device | Select / data | When to use it |
|---|---|---|
| [SAM #xxFF](sam.png) | `#01FF / #00FF` | Direct connection or ZX-MultiSound. AYDiag sends `#F7` and `#FF` to `#FFFD` to switch the ZX-MultiSound clock on and off. |
| [TSFM Pro](tsfm.png) | `#FFFD / #BFFD` | Enable SAA1099 mode on the board first. AYDiag selects the chip with `#F7` and returns to PSG 1 with `#FF`. |

**Sound test** plays left then right for each channel A–F. In **Music test**, the bars show the left and right levels sent to the chip, from `0` to `F`. **T** indicates tone and **N** indicates noise.

To check channel A in **Register editor**, set R00 to `88`, R08 to `E3`, R10 to `03` and R14 to `01`, in that order. You should hear both sides. Change R00 to `08` for left only or `80` for right only.

| Channel A enabled | E-Tracker stereo levels |
|---|---|
| ![SAA1099 tone enable register](reg-saa.png) | ![Separate left and right levels per channel](saa-night.png) |

## MIDI OUT

Connect a synthesizer and select **128 std** for the current AY port A, **TS chip 1** or **TS chip 2** for a particular TurboSound chip, or **ShamaZX** for a parallel SAM2695. The AY interface sends 31,250 baud, 8N1 on port A bit 2. ShamaZX uses `#A1CF` for status and control and `#A0CF` for data.

**Last TX** shows sent messages. Listen to the synth or use a MIDI monitor to verify reception. For ShamaZX, **No ACK** means the interface did not acknowledge parallel mode. **TX timeout** means it did not become ready in time. Check the connection and press **Enter** to retry.

- **Sound test** plays a scale up and down, then varies velocity, pan and pitch bend on channel 1.
- **Channel test** plays four notes per channel. Listen for drums on General MIDI channel 10.
- **Music test** sends **System Reset** before each track. Save synth settings first. The bars show note velocity. See [MIDI files](music.md#midi).
- [Piano](#piano) uses the channel, program and velocity set in **Manual control**. **Enter** sends **Panic** on all 16 channels.

| Playing a chord | MIDI channel activity |
|---|---|
| ![Three notes held on the Spectrum keyboard](midi-piano.png) | ![MIDI note velocity by channel](midi-song.png) |

### Manual control

Choose a field with **Q/A** and adjust it with **O/P**. **Piano** shares the channel, program and velocity settings.

| Field | What Enter does |
|---|---|
| **Program** | Sends Program Change, 0–127, on the selected channel, 1–16. |
| **Note** or **Velocity** | Starts or releases a note. Middle C is 60. Velocity runs from 1 to 127. |
| **CC value** | Sends the selected controller and value. For pan, choose controller 10 and send 0, 127 and 64 for left, right and centre. |
| **Pitch bend** | Sends a value from 0 to 16,383. Centre is 8,192. |
| **Panic** | Releases sustain, silences all 16 channels and centres pitch bend. |

## Turbo Sound FM

Use this menu for the FM voices of two YM2203 chips. Use [AY / YM / TurboSound](#ay-ym-and-turbosound) for the SSG voices. The FM selectors are `#FB / #FA` and the status selectors are `#F9 / #F8` on the AY ports.

[Auto test](fm-auto.png) checks timers A and B, BUSY and independent chip selection. If readback is unreliable, try a 3.5 MHz CPU setting. **Sound test** plays six voices, four individual operators and eight algorithms. Use the generator to compare the Pure, Bell and Reed patches or vary feedback and modulation depth.

## SID

Select **SID #xxCF** for a register number in the high port byte, or **SID AY ports** for the `#FC` selector on `#FFFD`. Set **SID clock** to 1 MHz or 985,248 Hz to match the board. This setting affects the generator and sweeps. Music files supply their own register values.

**Auto test** checks the third oscillator and envelope through OSC3 and ENV3. **Sound test** exercises voices, waveforms, sync, ring modulation and low-, band- and high-pass filters. In the [generator](sid-generator.png), select Triangle for ring modulation. Try pulse width, ADSR, filter cutoff and resonance separately.

## OPL3

The YMF262 uses ports `#C4–#C7`. **Auto test** checks the two timers. To check extended mode, run **Sound test** and listen for 18 two-operator channels, six four-operator pairs, left and right outputs, eight waveforms and five percussion sounds.

In the generator, choose a channel or pair with **Mode** and a stereo output with **Output**. During [Music test](opl3-music.png), **Attack** marks a new note and **Sustain** a held note. In rhythm mode, channels 7–9 of the first bank show percussion.

## General Sound

**Save samples and modules before playback, Data bus test or RAM test.** Music test, Sound test and Piano reset the card on entry. The generator and its sweep reset the card when you start output. These operations erase loaded data.

**Piano** and **Signal generator** run on the GS processor. The four outputs are A/B left and C/D right. The generator supports sine, square, triangle and sawtooth tones from 1 to 16,000 Hz, plus noise and DC. Set amplitude, offset and square-wave duty cycle. Choose a channel mask and enable **Scan** to listen to the selected outputs one at a time. **Sweep** uses the whole mask. The pitch calculation assumes a standard 12 MHz GS. Exiting returns control to the card ROM.

**Auto test** checks communication through `#BB` and `#B3`. **Configuration** reports the ROM version, memory pages and total and free RAM. **UNKNOWN** means the ROM version string was not recognised.

**Sound test** plays a sample on channels A–D. **Music test** sends a MOD to the card for native playback. Use the [GS import option](music.md#mod-playback) for files beyond the Spectrum mixer's limits.

### Check the GS data bus

Press **Space** at the warning to cancel without accessing the card. **Enter** resets the card and loads a test program on its Z80. AYDiag verifies the upload before starting the exchange.

Each pass sends fixed, walking-bit, sequential and random command/data pairs. **Repeat** keeps the counters across passes. **Transfers HEX**, **Cmd errors HEX** and **Data errors HEX** count transfers and errors in hexadecimal. **Mask cmd/data** identifies the affected bits. **Last exp/got** shows the last mismatch.

Press **Space** to finish the current batch and return to the GS ROM. If **RESET GS REQUIRED** appears, reset the card manually.

| Command and data checks | Native MOD playback |
|---|---|
| ![GS transfer counts and error masks](gs-bus.png) | ![Module position and channel levels reported by GS](gs-mod.png) |

### Check GS RAM

Select **RAM test**. At the warning, **Space** cancels without accessing the card. **Enter** resets GS and **erases its RAM**. The card's Z80 writes each pattern across all banks in the ROM page table before reading it back. The four constant fills (`00`, `FF`, `55`, `AA`) exercise the data bits. **PAGE**, **HIGH** and **LOW** use the page number and the two address bytes to reveal mirrored banks and addresses.

The test then moves its code into checked RAM and runs the same patterns over the fixed 16 KiB, including the original code area. **RAM size KiB** includes this system area, so it can exceed the usable memory in **Configuration**. Banks excluded by the ROM are outside the test.

**Invalid GS page map** means AYDiag could not identify the banks safely. **Page mirrors fixed RAM** means a probe write to the selected bank also changed fixed RAM. The test stops before a full write can overwrite its code.

**RAM OK** means the pass completed and the ROM reported the same pages after restart. **GS page map changed** means the ROM found a different count or list of banks. **Repeat ON** continues until the first error or **Space**. Hold **Space** until the current 16 KiB block finishes. Returning to the ROM can take several seconds. If **RESET GS REQUIRED** appears, reset the card manually.

On **RAM ERROR**, note **Page HEX** (or **FIXED**), **Address HEX** and **Pattern**. **Exp/got HEX** shows the expected and actual bytes. **Bad bits HEX** shows their XOR. For example, `00 40` indicates a mismatch on bit 6.
