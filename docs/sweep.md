# Measuring frequency response

[Start AYDiag](../README.md) · [Device settings](devices.md)

A sweep plays a sequence of steady tones. You can measure each tone by hand or record the whole sweep and plot the result with [response.py](../tools/response.py).

## Set up the sweep

1. Select the device and output channel. Turn **Repeat** off. For a DAC, start with **SINE**, **Amplitude** 50% and **Offset / DC** 128.
2. Open **Signal generator**, select **Sweep → SETUP >** and press **Enter**.
3. Set **From Hz** and **To Hz**. For a downward sweep, start at the higher frequency. The last tone uses the requested endpoint.
4. Choose **Spacing**, **Step** and **Dwell frames**. For a first recording use **STANDARD**, step 1 and 50 frames (one second per tone).

| Spacing | Meaning of Step | Example |
|---|---|---|
| STANDARD | 1–12 positions in the [frequency table](../res/sweep.txt) | Step 1 starts at 31, 40, 50, 63 and 80 Hz. |
| LINEAR | 1–16,000 Hz | Step 100 adds or subtracts 100 Hz. |
| LOG | 1–100% | Step 25 multiplies by 1.25 going up and divides by 1.25 going down. |

**Dwell frames** ranges from 1 to 200 at 50 frames per second. Allow extra time for the meter to settle when checking low frequencies.

![Sweep controls with 12 percent logarithmic steps and one second per tone](response.png)

## Measure by hand

Press **Enter** to start, then **Enter** again to hold the current tone. Use **O/P** to step back or forward. Press **Enter** to resume or **Space** to mute the output and return to the generator.

Read **Calculated Hz** for the frequency the chip can produce at its assumed clock. Two nearby settings can select the same hardware period. If pitch differs throughout the range, check the board clock and CPU speed. For SID, choose **SID clock** before measuring.

Turbo Sound FM, SID and OPL3 support manual sweeps from 20 to 3,000 Hz. General Sound covers 1 to 16,000 Hz on the selected outputs and starts at 31 Hz by default. Starting a GS sweep clears the card’s RAM. The recording tool supports the four modes below.

## Record and plot a sweep

| Tool mode | Output | Default sweep | Available range |
|---|---|---|---|
| `ay` | AY, YM or one TurboSound channel | 31–16,000 Hz | 28–16,000 Hz |
| `saa` | SAA1099 with the selected L/R levels | 31–6,300 Hz | 31–7,800 Hz |
| `ula` | Beeper or Tape Out | 31–5,000 Hz | 1–5,000 Hz |
| `dac` | Covox or SounDrive | 31–5,000 Hz | 1–5,000 Hz |

1. Connect the line output to a suitable recorder input. Disable automatic gain control. Check that the loudest tone does not clip.
2. Start the recording before you press **Enter**. Record one full sweep without pausing or stepping manually.
3. Save a mono or stereo **16- or 24-bit PCM WAV** file. A sample rate of 48 kHz works for all four modes.
4. From the AYDiag directory, install NumPy once and run the tool. Replace `dac` with the mode for your output.

```sh
python -m pip install --target .deps "numpy>=1.26"
python tools/response.py dac capture.wav
```

If you changed the sweep settings, pass the same values to the tool. For a linear sweep from 1 to 2 kHz in 10 Hz steps with half a second per tone, run

```sh
python tools/response.py dac capture.wav --from-hz 1000 --to-hz 2000 --spacing linear --step 10 --frames 25
```

## Read the results

The tool writes `capture.csv` and `capture.svg` beside the recording. The CSV lists target and measured frequency, level in dBFS and relative level per channel. The plot uses 1 kHz as the reference for each channel, or the nearest requested point if the sweep skips 1 kHz. Red points indicate clipping.

The curve includes the sound source, its output circuitry and the recorder. Keep the gain, cables and recorder settings the same when comparing two boards.

| Problem | What to check |
|---|---|
| No matching sweep | Check the selected mode, range, spacing, step and dwell time. Include the first and last tones. |
| Missing tone or unexpected frequency step | Increase dwell time or use wider steps. Each tone must last at least 12 periods of the lowest frequency in the sweep. |
| Too many points | Increase the step or split the sweep into runs of at most 512 points. |
| No relative curve for a channel | Check that the reference tone on that channel reaches at least −85 dBFS. |
| Clipping | Lower the recording level and record again. |
