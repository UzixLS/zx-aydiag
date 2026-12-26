# Building AYDiag

[Start AYDiag](../README.md) · [Hardware guide](devices.md)

You need GNU Make, a POSIX shell and [SjASMPlus](https://github.com/z00m128/sjasmplus) 1.20.2 or later with Lua enabled. Python is optional unless you run the tests or the PC tools.

## Build the images

Put `sjasmplus` on your `PATH` and run the following command from the project root.

```sh
make all
```

The output files are `build/main.sna`, `build/main.tap` and `build/main.trd`. SjASMPlus may warn that SAVETAP skips the system area below `#5E00`. AYDiag starts at `#6000`.

- `make run` builds the images and opens the disk in the emulator, which defaults to `unreal`.
- `make all VERSION=1.0.0` overrides the version on the opening screen. By default AYDiag uses the Git version or `dev` outside a repository.
- `make clean` removes `build/` and `.tmp/`. Move custom disk images and recordings out of those directories first.

### Windows

Install Cygwin with GNU Make. The batch wrapper looks for Make in `C:\cygwin64\bin` and on `PATH`. In PowerShell, run

```powershell
.\make.bat all
```

To use tools outside `PATH`, create `Makefile.local` next to `Makefile`. Use Cygwin paths without quotes and include only the settings you need.

```makefile
SJASMPLUS = /cygdrive/c/Tools/sjasmplus/sjasmplus.exe
PYTHON = /cygdrive/c/Python312/python.exe
EMULATOR = /cygdrive/c/Emulators/UnrealSpeccy/unreal.exe
```

## Run the tests

Use Python 3.12 with the native SkoolKit simulators, NumPy and py65. Install the dependencies with the same interpreter that runs the tests.

```sh
python3 -m pip install --target .deps -r tests/requirements.txt
make test
```

For Windows with Python on `PATH`, run

```powershell
python -m pip install --target .deps -r tests/requirements.txt
.\make.bat test PYTHON=python.exe
```

The suite runs the assembled Z80 code. It boots the tape through the 128K ROM, exercises disk reads and retries, checks the disk reference against the menus and compares port activity with expected results. A second simulated Z80 runs the General Sound bus and RAM tests, piano and generator. Tests check memory patterns, mirrored banks, error reports, DAC addresses, oscillator steps and sample timing. Check the analogue outputs, stereo wiring and filters on physical hardware.

### TR-DOS boot layout

The BASIC portion of **boot.B** must fit in 250 bytes. TR-DOS adds five bytes to the BASIC length, reads the full sectors and always reads a tail sector. At 251 bytes it consumes the first sector of machine code. The loader uses the next-sector cursor at #5CF4 to start the main read and saves it for retries.

## Source layout

[main.asm](../src/main.asm) assembles the program and banked modules. [build.asm](../src/build.asm) adds the loaders, music and disk reference. The program uses IM2 at `#8000` and reserves `#BE00–#BFFF` for the stack.

| Bank at `#C000` | Snapshot and tape | Disk |
|---|---|---|
| 0 | Embedded music and register streams | Directory and first 16 KiB of a file |
| 1 | MIDI OUT, General Sound and opening screen | Same |
| 3 | First part of the MIDI file | Free |
| 4 | MOD and remaining MIDI data | Second 16 KiB of a file |
| 6 | MOD mixer, samples and volume tables | Same |
| 7 | AY digital checks and reports, Turbo Sound FM, SID, OPL3 and stream player | Same |

### Add a device

1. Create a module under [src/devices](../src/devices). Define a `test_t` entry for each test with its name and `init`, `step`, `draw` and `stop` handlers. The optional final byte of a test descriptor selects the operation for shared handlers independently of menu order. Terminate test and option tables with `dw 0`.
2. Add a `device_t` entry in [registry.asm](../src/devices/registry.asm). Use `no_options` when appropriate. The optional port display handler receives the screen position in HL, writes up to 12 characters and leaves HL after the last one.
3. Handle `var_input_key` in `step`. Call `core.refresh` to redraw and `core.finish` to complete a pass. Make `stop` silence every active output even if called twice. Restore SP and return with interrupts enabled.
4. For a register editor, follow the [SAA1099 implementation](../src/devices/saa1099/editor.asm). For a sweep, pass a `sweep_t` descriptor in HL to `sweep.open`. Read `sweep.nominal` and write the achieved frequency to `sweep.actual`.
5. Update the [disk reference](quick-reference.txt) using printable ASCII and at most 42 characters per line. Match the menu labels exactly. The [test device](../tests/device.asm) shows how registration and paging work.

## Credits

The AYDiag code is distributed under the [GNU General Public License, version 3](../LICENSE). See the [music credits](music.md#included-tracks) for the bundled tracks.

- The keyboard handler and MIDI transmitter draw on [ZX MIDI Player](https://github.com/UzixLS/zx-midiplayer).
- The [PT3 decoder](../src/audio/pt3/decoder.asm) adapts S. V. Bulba's PT3PROM.asm from z88dk.
- The [E-Tracker decoder](../src/audio/etracker/decoder.asm) adapts [Stefan Drissen's disassembly](https://github.com/stefandrissen/e-tracker-player) of the ESI player via [z88dk](https://github.com/z88dk/z88dk/blob/master/libsrc/psg/saa1099/etracker/etracker.asm). AYDiag assigns channel D to the D–F noise and envelope group. Tracks written for the older routing may sound different.
