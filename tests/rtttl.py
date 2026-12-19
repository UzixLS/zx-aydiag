"""RTTTL integration checks against the assembled player and ULA output."""
from pathlib import Path
import re
import sys

from machine import BUILD, Root, Spectrum

sys.path.insert(0, str(Path('tools').resolve()))
from add_music import add_tracks

GRAVITY = Path('res/music/gravity-falls-2-2-arepeggios.rtttl')
TOCCATA = Path('res/music/toccata-no-24-in-d-minor.rtttl')


def rtttl_pitch():
    # First F4, with Enter held, an unbound key and Caps Shift.
    for frame, clock in [(69888,3500000),(70908,3546900),(71680,3584000)]:
        for key in ('!', 'K', '^'):
            z = Spectrum(period=frame)
            z.choose(Root.ULA)
            z.press('A')
            z.press('A')
            z.frame('!')
            assert z.val('synth.actual',2) == 349
            duration = z.val('synth.duration',2)
            z.out.clear()
            for _ in range(20):
                z.frame(key)
                if z.val('synth.actual',2) != 349:
                    break
            assert z.val('synth.actual',2) == 294
            assert duration == len(z.out)
            edges = [i for i in range(1,len(z.out)) if not z.out[i-1][2]&16 and z.out[i][2]&16]
            assert abs((len(edges)-1)*clock/(250*(edges[-1]-edges[0]))-349.23) < 1
            z.frame()
            z.press(' ')
            assert z.val('core.state') == 1 and not z.val('synth.running')


def check_song(z, source, bpm, count):
    # Both scores specify duration and octave explicitly. Compare each actual
    # OUT sequence with equal temperament and the score's BPM.
    data = source.read_bytes()
    start = z.val('rtttl.title',2)
    assert bytes(z.mem[start:start+len(data)+1]) == data + b'\0'
    title, _, score = data.decode('ascii').strip().split(':')
    assert title in z.screen()
    notes = score.split(',')
    assert len(notes) == count
    for i, token in enumerate(notes):
        length, note, sharp, octave, dot = re.fullmatch(r'(\d+)([a-gp])(#?)(\d?)(\.?)', token).groups()
        samples = 14336 * 240 / bpm / int(length) * (1.5 if dot else 1)
        if not i:
            samples -= 280  # key release after ENTER or P
        z.out.clear()
        z.frame()
        assert z.val('playlist.valid'), (i, token)
        assert abs(len(z.out) - (i == count-1) - samples) <= 1, (i, token)
        if note == 'p':
            assert not any(v & 16 for _,_,v in z.out)
            continue
        midi = 12*(int(octave)+1) + 'c d ef g a b'.index(note) + bool(sharp)
        target = 440 * 2**((midi-69)/12)
        edges = [b[0] for a,b in zip(z.out,z.out[1:]) if b[2]&16 and not a[2]&16]
        hz = (len(edges)-1)*3584000/(edges[-1]-edges[0])
        # Account for integer Hz tuning and one sample of edge quantization.
        assert abs(hz - target) < 1 + target/samples, (i, token, hz)
    assert z.val('core.finished') and not z.val('synth.running') and z.out[-1][2] == 7


def rtttl_songs():
    for disk in (False, True):
        z = Spectrum(period=71680)
        if disk:
            z.mount((BUILD/'main.trd').read_bytes())
            z.mem[z.labels['disk_mode']] = 1
        z.choose(Root.ULA)
        z.choose(2)
        check_song(z, GRAVITY, 83, 211)
        if disk:
            assert z.val('playlist.count') == 2 and 'GRAVITY.RTT' in z.screen()
            z.press('P')
            assert 'TOCCATA.RTT' in z.screen()
            check_song(z, TOCCATA, 150, 535)
            z.press('P')
            assert 'GRAVITY.RTT' in z.screen() and z.val('synth.actual',2) == 349


def custom_song(data):
    path = BUILD/'User.rtttl'
    path.write_bytes(data)
    disk, names = add_tracks((BUILD/'main.trd').read_bytes(), [path])
    assert names == ['USER.RTT']
    z = Spectrum(period=69888)
    z.mount(disk)
    z.mem[z.labels['disk_mode']] = 1
    z.choose(Root.ULA)
    z.choose(2)
    z.press('O')
    assert 'USER.RTT' in z.screen() and z.val('playlist.valid')
    return z


def rtttl_files():
    data = b'Bourr\xe9e: B = 120, O=3, D=8, V=15, S=normal : A, C_.4,\r\n H4.,,16#F5, 4P&, a7;,\r\n'
    z = custom_song(data)
    assert bytes(z.mem[0xc000:0xc000+len(data)]) == data
    assert 'Bourr e' in z.screen()
    for hz, duration in [(220,3500-280), (277,5250), (494,5250), (0,3500),
                         (740,1750), (0,4667), (3520,6125)]:
        assert z.val('synth.duration',2) == duration
        assert (z.val('synth.actual',2) if z.val('synth.delta',2) else 0) == hz
        z.frame()
    assert z.val('core.finished')

    # The terminator at #FFFF must not wrap into the ROM.
    z = custom_song(b'Default::'.ljust(16382) + b'a')
    assert z.val('synth.actual',2) == 1760
    assert z.val('synth.duration',2) == round(14000*60/63)-280
    z.frame()
    assert z.val('core.finished')

    # Slow dotted whole note and rest both exceed the 16-bit DDS counter.
    z = custom_song(b'Slow:b=25:1a3.,1p,32c7')
    for samples, audible in [(201600-280,True), (134400,False)]:
        z.out.clear()
        cursor = z.val('rtttl.cursor',2)
        for _ in range(8):
            z.until('core.loop', 4000000)
            if z.val('rtttl.cursor',2) != cursor:
                break
        assert len(z.out) == samples
        assert any(v & 16 for _,_,v in z.out) == audible
    assert z.val('synth.actual',2) == 2093
    z.frame()
    assert z.val('core.finished')

    z = custom_song(b'Fast:b=900:d4,32p,32g7')
    z.frame()
    assert z.val('synth.duration',2) == 117 and not z.val('synth.delta',2)
    z.frame()
    assert z.val('synth.duration',2) == 117 and z.val('synth.actual',2) == 3136
    z.frame()
    assert z.val('core.finished')

    z = custom_song(b'Broken::c,3d')
    z.frame()
    assert 'Invalid file' in z.screen() and not z.val('synth.running')
    z.press('P')
    assert 'GRAVITY.RTT' in z.screen() and z.val('playlist.valid')
