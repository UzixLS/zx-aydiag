"""Build Sidewalk, an original four-part score for the AYDiag DAC test.

Uses only the Python standard library. The checked-in result is ready for
INCBIN, so this script is only needed to change the music.
"""
from math import exp, pi, sin
from pathlib import Path
from random import Random
import struct

RATE = 8000
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'res/music/sidewalk.ad4'


def notes(bar):
    """16th notes. A dot is silence, a dash sustains the previous pitch."""
    scale = 'C D EF G A B'
    result = []
    for token in bar.split():
        if token == '.':
            result.append(0)
        elif token == '-':
            result.append(result[-1])
        else:
            note = scale.index(token[0]) + 12*(1+int(token[-1]))
            result.append(note + ('#' in token) - ('b' in token))
    assert len(result) == 16 and max(result) < 96, bar
    return result


# A is the lead, B the bass, C the answering keys and D the rhythm part.
# Each part takes one beat alone at the start to make wiring errors audible.
intro = [(74,0,0,0), (77,0,0,0), (81,0,0,0), (84,0,0,0),
         (0,38,0,0), (0,38,0,0), (0,45,0,0), (0,50,0,0),
         (0,0,65,0), (0,0,69,0), (0,0,72,0), (0,0,76,0),
         (0,0,0,1), (0,0,0,3), (0,0,0,2), (0,0,0,4)]

# Root, fifth, octave, passing note and a four-note chord voicing.
chords = {
    'Dm': (38,45,50,42, (65,69,72,76)),
    'G':  (31,38,43,35, (65,69,71,76)),
    'C':  (36,43,48,44, (64,67,71,74)),
    'A':  (33,40,45,37, (64,67,69,73)),
    'F':  (29,36,41,39, (64,65,69,72)),
    'Em': (40,47,52,39, (62,67,71,74)),
    'Bb': (34,41,46,32, (62,65,69,72)),
}
melody = [
    ('Dm', 'D5 - . A4 C5 D5 . F5 - E5 D5 . A4 - . C5'),
    ('G',  'B4 - D5 . E5 - . G5 - - E5 D5 . B4 A4 .'),
    ('C',  'G4 C5 - E5 - . D5 E5 G5 - . E5 D5 - C5 .'),
    ('A',  'A4 - C#5 E5 . G5 - F5 E5 - C#5 . A4 C#5 E5 .'),
    ('F',  'A5 - - G5 . F5 E5 . C5 - A4 C5 - E5 F5 .'),
    ('Em', 'G5 - E5 D5 . B4 G4 . B4 - D5 E5 - - . .'),
    ('Dm', '. A4 D5 F5 . E5 D5 . . F5 A5 C6 - A5 F5 .'),
    ('A',  'E5 - . . . . A4 . C#5 - . . E5 G5 A5 .'),
    ('Dm', 'D5 - . A4 C5 D5 . F5 - E5 D5 . F5 A5 C6 .'),
    ('G',  'B5 - A5 G5 . E5 D5 . B4 - D5 E5 G5 - A5 .'),
    ('C',  'G5 E5 - D5 C5 . E5 G5 B5 - . G5 E5 D5 C5 .'),
    ('A',  'C#5 E5 G5 . A5 - G5 . E5 - C#5 . E5 G5 A5 .'),
    ('Bb', 'Bb5 - A5 F5 . D5 C5 . Bb4 D5 . F5 A5 - F5 .'),
    ('A',  'E5 - C#5 A4 . C#5 E5 G5 A5 - . G5 E5 C#5 A4 .'),
    ('Dm', 'D5 - F5 A5 - - . F5 E5 D5 - - - . . .'),
]


def score():
    yield from intro
    for bar, (key, line) in enumerate(melody, 1):
        r, f, o, p, (a,b,c,d) = chords[key]
        bass = [r,r,0,f, 0,o,0,r, f,f,0,r, o,0,f,p]
        keys = [0,0,a,b, c,0,d,0, 0,b,c,0, d,c,0,b]
        if bar % 2 == 0:
            bass = [r,0,r,0, f,0,o,o, 0,r,f,0, o,f,0,p]
            keys = [0,a,c,0, d,c,0,b, 0,a,0,b, c,0,d,0]
        drums = '1030203010312030' if bar % 2 else '1031203010312034'
        if bar in (4, 8, 12, 14):
            drums = '1030203010312242'
        if bar == 15:
            bass = [r,r,0,f, o,o,0,0, f,r,r,r,r,0,0,0]
            keys = [a,b,c,d,0,0,c,b,a,d,c,b,a,0,0,0]
            drums = '1030203011003000'
        yield from zip(notes(line), bass, keys, map(int, drums), strict=True)


def instruments():
    # Normalized, zero-centred periodic waves. Each drum is a 128 ms
    # one-shot whose 256 samples run at one quarter of the output rate.
    phase = [2*pi*i/256 for i in range(256)]
    for harmonics in ((.58,.13,.09), (.66,.20,.09,.04), (.43,.26,0,.13,.05)):
        yield [sum(gain*sin(h*t) for h,gain in enumerate(harmonics,1)) for t in phase]
    rng = Random(1977)
    noise = [rng.uniform(-1,1) for _ in phase]
    t = [i*4/RATE for i in range(256)]
    kick = [sin(2*pi*(53*x+2.6*(1-exp(-x*59))))*exp(-x*28) for x in t]
    snare = [(.62*n+.35*sin(2*pi*181*x))*exp(-x*27) for x,n in zip(t,noise)]
    hat = [(n-noise[i-1])*.34*exp(-x*74) for i,(x,n) in enumerate(zip(t,noise))]
    follow = [(.53*n+.33*sin(2*pi*119*x))*exp(-x*22) for x,n in zip(t,noise)]
    for drum in (kick,snare,hat,follow):
        drum[0] = drum[-1] = 0
        yield drum


def build():
    # One page of tuning + metadata, seven pages of PCM, four of score.
    table = [0]+[64]*4+[round(65536*440*2**((m-69)/12)/RATE) for m in range(5,96)]
    header = struct.pack('<96H4s16s', *table, b'AD4\x01', b'Sidewalk'.ljust(16)).ljust(256, bytes(1))
    waves = bytes(128+round(112*v) for wave in instruments() for v in wave)
    pattern = bytes(x for row in score() for x in row)
    assert len(waves) == 1792 and len(pattern) == 1024
    return header + waves + pattern


if __name__ == '__main__':
    OUT.write_bytes(build())
