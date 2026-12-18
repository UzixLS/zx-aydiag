"""Measure AYDiag's stepped sweep in a mono or stereo PCM recording."""
import argparse
import csv
from pathlib import Path
import wave
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / ".deps"))
import numpy as np


CENTRES = np.loadtxt(Path(__file__).resolve().parents[1] / 'res/sweep.txt')
POINTS = {'ay': 28, 'saa': 24, 'dac': 23, 'ula': 23}


def schedule(device, from_hz=31, to_hz=None, spacing='standard', step=None):
    """Match the integer steps, rounding and endpoint clipping on the Z80."""
    lower, upper = {'ay': (28,16000), 'saa': (31,7800)}.get(device, (1,5000))
    if to_hz is None:
        to_hz = int(CENTRES[POINTS[device]-1])
    if not (lower <= from_hz <= upper and lower <= to_hz <= upper):
        raise ValueError(f'Frequency outside {lower}..{upper} Hz')
    if step is None:
        step = {'standard': 1, 'linear': 100, 'log': 12}[spacing]
    if not 1 <= step <= {'standard': 12, 'linear': 16000, 'log': 100}[spacing]:
        raise ValueError(f'Invalid {spacing} step')
    direction = 1 if from_hz < to_hz else -1
    grid = CENTRES[::direction].astype(int).tolist()
    points = [from_hz]
    while points[-1] != to_hz:
        f = points[-1]
        if spacing == 'standard':
            ahead = [g for g in grid if (g-f)*direction > 0]
            nxt = ahead[step-1] if len(ahead) >= step else to_hz
        elif spacing == 'linear':
            nxt = f + direction*step
        else:
            denominator = 100 if direction > 0 else 100 + step
            delta = max(1, (f*step + denominator//2)//denominator)
            nxt = f + direction*delta
        points.append(min(nxt, to_hz) if direction > 0 else max(nxt, to_hz))
    return np.array(points)


def read(path):
    with wave.open(str(path), 'rb') as src:
        rate, channels, width = src.getframerate(), src.getnchannels(), src.getsampwidth()
        if channels not in (1, 2) or width not in (2, 3):
            raise ValueError('Use mono/stereo 16- or 24-bit PCM WAV')
        data = src.readframes(src.getnframes())
    if width == 3:
        b = np.frombuffer(data, 'u1').reshape(-1, 3).astype(np.int32)
        samples = (b[:, 0] + 256*b[:, 1] + 65536*b[:, 2] + 8388608) % 16777216 - 8388608
    else:
        samples = np.frombuffer(data, '<i2')
    return rate, samples.reshape(-1, channels).astype(float) / 2**(8*width-1)


def generated_hz(device, tones):
    """Apply the generator's period rounding before matching the recording."""
    if device == 'ay':
        return 110841 / np.floor(110841/tones + .5)
    if device == 'saa':
        # Use the first octave with a rounded divisor of at least 256.
        clock = np.full(len(tones), 15625.)
        while True:
            divisor = np.floor(clock/tones + .5)
            if np.all(divisor >= 256):
                return clock / np.minimum(divisor, 511)
            clock[divisor < 256] *= 2
    return tones


def interpolate(spectrum, peak):
    """Estimate a peak between FFT bins by fitting the log magnitude."""
    if 0 < peak < len(spectrum)-1:
        a, b, c = np.log(np.maximum(spectrum[peak-1:peak+2], 1e-14))
        if a+c < 2*b:
            return peak + .5*(a-c)/(a-2*b+c)
    return peak


def locate(rate, data, tones, dwell):
    # Find whole stable notes, allowing leading silence and accumulated timing drift.
    hop = max(1, round(rate * dwell * .05))
    length = hop * 4
    channel = data[:, np.argmax(np.std(data, axis=0))]
    if len(channel) < len(tones)*rate*dwell*.94:
        raise ValueError('Recording is too short for this sweep')
    kernel = np.hanning(length)
    estimates = []
    for pos in range(0, len(channel)-length+1, hop):
        part = channel[pos:pos+length]
        spectrum = np.abs(np.fft.rfft((part-part.mean())*kernel, n=2*length))
        estimates.append(interpolate(spectrum, spectrum.argmax())*rate/(2*length))
    estimates = np.array(estimates)
    start, interval = align(estimates, tones, dwell, rate/hop)
    # A clock offset can look like a different dwell on a linear ramp.
    # Refit time against the common pitch scale of the candidate steps.
    centres = np.rint((start+(np.arange(len(tones))+.5)*interval)*rate/hop-2).astype(int)
    scale = np.median(estimates[centres] / tones)
    if .0005 < abs(scale-1) < .08:
        return align(estimates, tones*scale, dwell, rate/hop)
    return start, interval


def align(estimates, tones, dwell, hops_per_second):
    # Sample the contour at most 64 times. This also bounds the memory
    # needed to find a long, densely spaced sweep.
    indices = np.linspace(0, len(tones)-1, min(64, len(tones)), dtype=int)
    distances = np.abs(estimates[None, :]/tones[indices, None]-1)
    matches = np.maximum(0, 1-distances/.105)**2
    best, start, step = 0, 0, 0
    intervals = np.arange(.95*dwell, 1.09*dwell+.01, dwell*min(.0025, .15/len(tones)))
    for interval in sorted(intervals, key=lambda dt: abs(dt-dwell)):
        widths = np.rint((indices[:, None] + np.arange(.2, .81, .1))
                         * interval*hops_per_second - 2).astype(int)
        count = len(estimates)-widths.max()
        if count <= 0:
            continue
        score = np.zeros(count)
        for row, offsets in zip(matches, widths):
            for offset in offsets:
                score += row[offset:offset+count]
        if score.max() > best:
            best = score.max()
            choices = np.flatnonzero(score == best)
            start, step = choices[len(choices)//2]/hops_per_second, interval
    if best < len(indices)*3:
        raise ValueError('No matching complete sweep found. Check device, levels and recording speed')
    return start, step


def measure(path, device, frames=50, **settings):
    tones = schedule(device, **settings)
    dwell = frames/50
    if not 1 <= frames <= 200 or dwell*tones.min() < 12:
        raise ValueError('Use 1..200 frames and at least 12 periods at the lowest frequency')
    if len(tones) > 512:
        raise ValueError('Use a bigger step or split the sweep into groups of up to 512 points')
    rate, data = read(path)
    if rate < 2.2*tones.max():
        raise ValueError('Sample rate too low for the requested sweep')
    expected = generated_hz(device, tones)
    if len(tones) > 1 and expected[0] == expected[-1]:
        raise ValueError('All points use the same hardware period. Widen the sweep')
    start, interval = locate(rate, data, expected, dwell)
    rows = []
    for i, target in enumerate(tones):
        centre = round(rate*(start+(i+.5)*interval))
        radius = round(rate*.23*dwell)
        part = data[centre-radius:centre+radius]
        window = np.hanning(len(part))
        size = 1 << (len(part)*8-1).bit_length()
        fft = np.fft.rfft((part-part.mean(0))*window[:,None], n=size, axis=0)
        lo, hi = round(.91*expected[i]*size/rate), round(1.09*expected[i]*size/rate)
        spectrum = np.abs(fft)
        envelope = spectrum.max(axis=1)
        peak = lo + envelope[lo:hi].argmax()
        amplitude = spectrum[peak]*2/window.sum()
        # Reject silence, noise and the sidelobes of an unrelated tone.
        if (peak in (lo, hi-1) or amplitude.max() < 10**(-85/20)
                or amplitude.max() < .25*np.std(part, axis=0).max()):
            raise ValueError(f'No reliable tone at step {i+1} ({target} Hz)')
        hz = interpolate(envelope, peak)*rate/size
        level = 20*np.log10(np.maximum(1e-8, amplitude))
        rows.append((target, hz, level, np.max(abs(part),axis=0) >= .9999))

    # Allow one common clock error, not a separate detuning per point.
    # DDS rounding contributes up to 0.11 Hz, even with a perfect clock.
    measured = np.array([row[1] for row in rows])
    scale = np.median(measured / expected)
    tolerance = .18 + .04/dwell + .00015*expected
    bad = np.flatnonzero(abs(measured - scale*expected) > tolerance)
    if len(bad):
        i = bad[0]
        raise ValueError(f'Sweep mismatch at step {i+1}: expected {scale*expected[i]:.2f} Hz '
                         f'after clock correction, measured {measured[i]:.2f} Hz')
    # A missing step can fit inside the absolute tolerance when adjacent
    # points are close. Check each transition against half its own spacing.
    # AY and SAA can legitimately use the same period for several points.
    changes = scale * np.diff(expected)
    missed = np.flatnonzero((changes != 0) &
                            (abs(np.diff(measured) - changes) > .5 * abs(changes)))
    if len(missed):
        i = missed[0]
        raise ValueError(f'Frequency did not follow the sweep from step {i+1} to {i+2}. '
                         'Check Hold, step size and dwell time')
    reference = rows[np.argmin(abs(tones-1000))][2]
    return [(f, measured, level, level-reference, clip) for f,measured,level,clip in rows]


def export(path, rows):
    ref_hz, _, reference, *_ = min(rows, key=lambda row: abs(row[0]-1000))
    ref_name = '1 kHz' if ref_hz == 1000 else f'{int(ref_hz)} Hz'
    column = 'dB_relative_1k' if ref_hz == 1000 else f'dB_relative_{int(ref_hz)}Hz'
    with path.with_suffix('.csv').open('w', newline='') as dest:
        out = csv.writer(dest)
        out.writerow(['channel','nominal_hz','measured_hz','dBFS',column,'clipped'])
        for target, freq, level, relative, clip in rows:
            for c, value in enumerate(level):
                out.writerow([c+1, int(target), round(freq,2), round(value,2),
                              round(relative[c],2) if reference[c] > -85 else '', int(clip[c])])
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="960" height="490" '
           'font-family="sans-serif" font-size="14" fill="#192844">',
           '<rect width="100%" height="100%" fill="#f7fafc"/>',
           f'<text x="60" y="28" font-size="19">AYDiag   /   Frequency response   ·   dB re {ref_name}</text>']
    low = min(25, min(row[0] for row in rows))
    def x(hz):
        return 64+842*np.log(hz/low)/np.log(20000/low)

    def y(db):
        return 150-6*np.clip(db,-48,12)

    for hz in (4,8,16,31,63,125,250,500,1000,2000,4000,8000,16000):
        if hz < low:
            continue
        svg.append(f'<path d="M{x(hz)} 78V438" stroke="#dee5ec"/>'
                   f'<text x="{x(hz)}" y="460" text-anchor="middle">{hz}</text>')
    for db in range(-48,13,6):
        svg.append(f'<path d="M64 {y(db)}H906" stroke="#c7d6e2"/>'
                   f'<text x="52" y="{y(db)+5}" text-anchor="end">{db}</text>')
    for c, ref in enumerate(reference):
        color = ['#1557ba','#b2461a'][c]
        if ref < -85:
            continue
        svg.append(f'<text x="{60+280*c}" y="57" fill="{color}">CH {c+1}   ·   {ref_name} = {ref:.1f} dBFS</text>')
        points = ' '.join(f'{x(f):.2f},{y(rel[c]):.2f}' for _,f,_,rel,_ in rows)
        svg.append(f'<polyline points="{points}" fill="none" stroke="{color}" stroke-width="2"/>')
        for _,f,_,rel,clip in rows:
            ink = '#dc2626' if clip[c] else color
            svg.append(f'<circle cx="{x(f)}" cy="{y(rel[c])}" r="3" fill="{ink}">'
                       f'<title>{f:.2f} Hz, {rel[c]:+.2f} dB</title></circle>')
    svg.append('<text x="915" y="460">Hz</text></svg>')
    path.with_suffix('.svg').write_text(chr(10).join(svg), encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('device', choices=POINTS)
    parser.add_argument('recording', type=Path)
    parser.add_argument('--from-hz', type=int, default=31)
    parser.add_argument('--to-hz', type=int)
    parser.add_argument('--spacing', choices=['standard','linear','log'], default='standard')
    parser.add_argument('--step', type=int, help='grid points, Hz or percent')
    parser.add_argument('--frames', type=int, default=50, help='dwell in 20 ms frames')
    args = parser.parse_args()
    try:
        result = measure(args.recording, args.device, args.frames, from_hz=args.from_hz,
                         to_hz=args.to_hz, spacing=args.spacing, step=args.step)
        export(args.recording, result)
        if any(np.any(row[-1]) for row in result):
            print('Clipping detected. Lower recording level and repeat.')
        print(args.recording.with_suffix('.csv'), args.recording.with_suffix('.svg'))
    except (ValueError, wave.Error, OSError) as exc:
        parser.error(str(exc))
