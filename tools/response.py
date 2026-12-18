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


def locate(rate, data, tones):
    # Find whole stable notes, allowing leading silence and accumulated timing drift.
    hop = round(rate * .05)
    length = hop * 4
    channel = data[:, np.argmax(np.std(data, axis=0))]
    if len(channel) < len(tones)*rate*.94:
        raise ValueError('Recording is too short for this sweep')
    kernel = np.hanning(length)
    estimates = []
    for pos in range(0, len(channel)-length+1, hop):
        part = channel[pos:pos+length]
        spectrum = np.abs(np.fft.rfft((part-part.mean())*kernel))
        estimates.append(spectrum.argmax()*rate/length)
    matches = np.abs(np.array(estimates)[None, :]/tones[:, None]-1) < .105
    best, start, step = 0, 0, 0
    for interval in np.arange(.95, 1.091, .0025):
        widths = np.rint((np.arange(len(tones))[:, None] + np.arange(.2, .81, .1))
                         * interval*rate/hop - 2).astype(int)
        count = len(estimates)-widths.max()
        if count <= 0:
            continue
        score = np.zeros(count)
        for row, offsets in zip(matches, widths):
            for offset in offsets:
                score += row[offset:offset+count]
        if score.max() > best:
            best, start, step = score.max(), int(score.argmax())*hop/rate, interval
    if best < len(tones)*4:
        raise ValueError('No matching complete sweep found. Check device, levels and recording speed')
    return start, step


def measure(path, device):
    rate, data = read(path)
    tones = CENTRES[:POINTS[device]]
    if rate < 2.2*tones.max():
        raise ValueError('Sample rate too low for the requested sweep')
    start, interval = locate(rate, data, tones)
    rows = []
    for i, target in enumerate(tones):
        centre = round(rate*(start+(i+.5)*interval))
        radius = round(rate*.23)
        part = data[centre-radius:centre+radius]
        window = np.hanning(len(part))
        size = 1 << (len(part)*8-1).bit_length()
        fft = np.fft.rfft((part-part.mean(0))*window[:,None], n=size, axis=0)
        lo, hi = round(.91*target*size/rate), round(1.09*target*size/rate)
        band = np.abs(fft[lo:hi])
        peak = band.max(axis=1).argmax()
        amplitude = band[peak]*2/window.sum()
        level = 20*np.log10(np.maximum(1e-8, amplitude))
        rows.append((target, (lo+peak)*rate/size, level, np.max(abs(part),axis=0) >= .9999))
    reference = rows[list(tones).index(1000)][2]
    return [(f, measured, level, level-reference, clip) for f,measured,level,clip in rows]


def export(path, rows):
    reference = next(row[2] for row in rows if row[0] == 1000)
    with path.with_suffix('.csv').open('w', newline='') as dest:
        out = csv.writer(dest)
        out.writerow(['channel','nominal_hz','measured_hz','dBFS','dB_relative_1k','clipped'])
        for target, freq, level, relative, clip in rows:
            for c, value in enumerate(level):
                out.writerow([c+1, int(target), round(freq,2), round(value,2),
                              round(relative[c],2) if reference[c] > -85 else '', int(clip[c])])
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="960" height="490" '
           'font-family="sans-serif" font-size="14" fill="#192844">',
           '<rect width="100%" height="100%" fill="#f7fafc"/>',
           '<text x="60" y="28" font-size="19">AYDiag   /   Frequency response   ·   dB re 1 kHz</text>']
    def x(hz):
        return 64+842*np.log(hz/25)/np.log(20000/25)

    def y(db):
        return 150-6*np.clip(db,-48,12)

    for hz in (31,63,125,250,500,1000,2000,4000,8000,16000):
        svg.append(f'<path d="M{x(hz)} 78V438" stroke="#dee5ec"/>'
                   f'<text x="{x(hz)}" y="460" text-anchor="middle">{hz}</text>')
    for db in range(-48,13,6):
        svg.append(f'<path d="M64 {y(db)}H906" stroke="#c7d6e2"/>'
                   f'<text x="52" y="{y(db)+5}" text-anchor="end">{db}</text>')
    for c, ref in enumerate(reference):
        color = ['#1557ba','#b2461a'][c]
        if ref < -85:
            continue
        svg.append(f'<text x="{60+280*c}" y="57" fill="{color}">CH {c+1}   ·   1 kHz = {ref:.1f} dBFS</text>')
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
    args = parser.parse_args()
    try:
        result = measure(args.recording, args.device)
        export(args.recording, result)
        if any(np.any(row[-1]) for row in result):
            print('Clipping detected. Lower recording level and repeat.')
        print(args.recording.with_suffix('.csv'), args.recording.with_suffix('.svg'))
    except (ValueError, wave.Error, OSError) as exc:
        parser.error(str(exc))
