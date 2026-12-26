"""Rebuild the three original, short polyphonic diagnostic pieces."""
from pathlib import Path
from register_music import Stream

DEST = Path(__file__).resolve().parents[1]/'res'/'music'


def pitch(note, opl):
    hz = 440*2**((note-69)/12)
    rate = 14318180/288 if opl else 3500000/72
    for block in range(8):
        f = round(hz*2**((20 if opl else 21)-block)/rate)
        if f < (1024 if opl else 2048):
            return f & 255, (block << (2 if opl else 3)) | f >> 8
    raise ValueError(note)


def prism():
    music = Stream(0, 'Prism')
    init = []
    for ch in range(6):
        bank, n = divmod(ch, 3)
        init.append((bank, 0xb0+n, 0x1c))
        for op in range(4):
            for r, v in zip(range(0x30, 0xa0, 16),
                            (1+(op == 0)*(n+1), (32, 24, 38, 29)[op], 31, 9, 4, 0x5e, 0)):
                init.append((bank, r+4*op+n, v))
    music.frame(0, init)
    melody = [64,67,71,74,72,67,64,62,60,64,69,72,71,66,63,59]
    for i in range(32):
        root = (40,36,33,35)[i//4 % 4]
        notes = (melody[i%16], root, root+19, melody[(i-2)%16]-12, root+12, root+24)
        events = []
        for ch, note in enumerate(notes):
            if ch not in (0, 3) and i%4:
                continue
            b, n = divmod(ch, 3)
            lo, hi = pitch(note, False)
            events.extend([(b, 0x28, n), (b, 0xa4+n, hi), (b, 0xa0+n, lo), (b, 0x28, 240+n)])
        music.frame(14, events)
    return music.finish()


def orbit():
    music = Stream(1, 'Orbit')
    init = [(0, 24, 12)]
    for n in (0, 7, 14):
        init.extend([(0, n+3, 5), (0, n+5, 0x14), (0, n+6, 0x87)])
    music.frame(0, init)
    melody = [69,72,76,79,76,72,74,76,69,72,74,77,76,74,72,71]
    for i in range(48):
        bass = (45,41,38,40,45,43,41,40)[i//4 % 8]
        events = []
        for n, note, wave in ((0, melody[i%16], 0x40), (7, bass, 0x20),
                              (14, bass+(12,19,24,19)[i%4], 0x10)):
            if n == 7 and i%4:
                continue
            f = round(440*2**((note-69)/12)*2**24/1000000)
            events.extend([(0,n+4,wave),(0,n,f&255),(0,n+1,f>>8),(0,n+4,wave+1)])
        events.append((0,3,3+i%9))
        music.frame(10, events)
    return music.finish()


def relay():
    music = Stream(2, 'Relay')
    init = [(1,5,1)]
    for bank in range(2):
        for n in range(3):
            init.append((bank, 0xc0+n, (16 << bank) | 4))
            for op in (0, 3):
                for r, v in zip((0x20,0x40,0x60,0x80,0xe0),
                                (1 if op else 2+n, 13 if op else 27, 0xf6, 0x47, bank)):
                    init.append((bank, r+n+op, v))
    music.frame(0, init)
    line = [62,69,72,76,74,69,65,64,62,65,67,70,69,64,61,57]
    for i in range(40):
        root = (38,41,43,45)[i//4 % 4]
        events = []
        for b in range(2):
            for n, note in enumerate((line[(i-3*b)%16]+12*b, root+12*b, root+19+5*b)):
                if n and i%4:
                    continue
                lo, hi = pitch(note, True)
                events.extend([(b,0xb0+n,0),(b,0xa0+n,lo),(b,0xb0+n,hi | 32)])
        music.frame(12, events)
    return music.finish()


if __name__ == '__main__':
    for name, song in [('prism.vgy', prism), ('orbit.sir', orbit), ('relay.vg3', relay)]:
        (DEST/name).write_bytes(song())
