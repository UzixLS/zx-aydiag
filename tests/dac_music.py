"""DAC music regression tests against samples emitted by the assembled Z80."""
import sys
import wave
from pathlib import Path

from machine import BUILD, Spectrum
import numpy as np

sys.path.insert(0, str(Path('tools').resolve()))
import sidewalk
from add_music import add_tracks

PORTS = {
    4: (0xff0f,0xff4f), 5: (0xfffb,0xff4f),
    6: (0xff0f,0xff1f,0xff4f,0xff5f), 7: (0xfff1,0xfff3,0xfff9,0xfffb),
}


def wav_disk():
    """Test AD4/WAV playlists without bundling PCM in the release."""
    path = BUILD/'mono.wav'
    with wave.open(str(path), 'wb') as out:
        out.setparams((1,1,8000,0,'NONE',''))
        out.writeframes(bytes((i*71) & 255 for i in range(32724)))
    disk, names = add_tracks((BUILD/'main.trd').read_bytes(), [path])
    assert names == ['MONO.WAV']
    for name in (b'PASO    MOD', b'TOXIC   MOD'):
        disk[disk.index(name,0,2048)] = 1
    return disk


def start(profile, disk=None, period=70908):
    z = Spectrum(period=period)
    if disk is not None:
        z.mount(disk)
        z.mem[z.labels['disk_mode']] = 1
    z.dac_menu(profile)
    assert z.val('dac.channels') == 0
    z.choose(1)
    return z


def render(profile, disk, rows=256):
    z = start(profile, disk)
    ports = PORTS[profile]
    n = len(ports)
    assert 'Sidewalk' in z.screen() and ('ABCD' if n==4 else 'AB--') in z.screen()
    assert z.val('playlist.valid')
    raw = bytearray()
    for i in range(rows):
        if i < 16:
            lights = z.mem[0x5800+14*32+2:0x5800+14*32+28]
            assert [lights[j] for j in (0,7,14,21)] == [
                0x20 if i//4==k else 0x38 for k in range(4)]
        z.out.clear()
        z.frame()
        if i == 255:
            assert z.val('core.finished')
            assert [(p,v) for _,p,v in z.out[-n:]] == [(p,128) for p in ports]
            del z.out[-n:]
        assert len(z.out) == 1024*n
        assert all(p == ports[j%n] for j,(_,p,_) in enumerate(z.out))
        stamps = [t for t,_,_ in z.out[::n]]
        assert set(np.diff(stamps)) == {443 if n == 4 else 445}
        raw.extend(v for _,_,v in z.out)
    z.press(' ')
    assert z.val('core.state') == 1 and not z.val('dac.channels')
    assert [(p,v) for _,p,v in z.out[-n:]] == [(p,128) for p in ports]
    return np.frombuffer(raw, np.uint8).reshape(-1,n)


def four_voices():
    image = wav_disk()
    score = sidewalk.build()
    assert score == Path('res/music/sidewalk.ad4').read_bytes()
    assert score == (BUILD/'music.bin').read_bytes()[-3072:]
    assert score not in (BUILD/'main.bin').read_bytes()
    quad = render(6, image)
    stereo = render(4, None)
    # Four independent solo beats, followed by simultaneous parts.
    for beat in range(4):
        part = quad[beat*4096:(beat+1)*4096]
        assert np.all(np.delete(part,beat,axis=1)==128)
        assert np.ptp(part[:,beat]) > 75
    assert np.all(np.std(quad[16384:],axis=0)>10)
    assert np.max(np.abs(np.corrcoef(quad[16384:].T)-np.eye(4))) < .25
    # Match the exact unsigned nine-bit mix of the two left and two right voices.
    mixed = quad.astype(np.uint16).reshape(-1,2,2).sum(axis=2)//2
    assert np.array_equal(stereo,mixed)
    assert np.array_equal(render(5, image, 32), stereo[:32768])
    assert np.array_equal(render(7, None, 32), quad[:32768])
    with wave.open(str(BUILD/'Sidewalk.wav'),'wb') as out:
        out.setparams((2,1,8000,0,'NONE',''))
        out.writeframes(stereo.tobytes())

    # Confirm the sample rate on all CPU timings including turbo.
    for frame, clock in [(69888,3500000),(70908,3546900),(71680,3584000),
                         (141816,7000000),(283632,14000000),(567264,28000000)]:
        for profile in (4,7):
            z = start(profile, period=frame)
            z.out.clear()
            z.frame()
            stamps = [t for t,p,_ in z.out if p==PORTS[profile][0]]
            assert len(stamps)==1024 and len(set(np.diff(stamps)))==1
            assert abs(clock/(stamps[1]-stamps[0])/8000-1)<.01

    # A renamed, lower-case track is discoverable, and a damaged first
    # score must never start the sample pump or leak old output names.
    disk, names = add_tracks(image, [Path('res/music/sidewalk.ad4')])
    assert names == ['SIDEWA-2.AD4']
    second = disk.index(b'SIDEWA-2AD4',0,2048)
    disk[second:second+11] = b'other   ad4'
    first = disk.index(b'SIDEWALKAD4',0,2048)
    disk[256*(16*disk[first+15]+disk[first+14])+192] = 0
    z = start(6, disk)
    assert 'Invalid file' in z.screen() and not z.val('playlist.valid')
    assert z.val('core.pump',2) == z.labels['core.wait_frame']
    z.press('O')
    assert 'other.ad4' in z.screen() and 'Sidewalk' in z.screen()
    z.press('P')
    assert 'Invalid file' in z.screen() and 'Drums' not in z.screen()
    z.press(' ')

    # A row crossing while a key is held must leave the track resumable.
    z = start(6)
    z.frame('K')
    assert z.val('four.remaining',2) == 1023
    z.frame('K')
    assert z.val('four.remaining',2) == 1023
    z.frame()
    z.frame()
    assert z.val('four.row') == 1
    z.mem[z.labels['core.repeat']] = 1
    z.mem[z.labels['four.row']] = 255
    z.frame()
    assert z.val('core.finished')
    z.frame()
    assert not z.val('core.finished') and z.val('four.row') == 0
    z.press(' ')
    assert z.val('core.state') == 1

    # Switching profiles in one run must repatch both outputs of each pair.
    z = start(4, image)
    z.press('P')
    assert 'MONO.WAV' in z.screen() and 'Lead' not in z.screen()
    z.out.clear()
    z.frame('K')
    assert [p for _,p,_ in z.out] == list(PORTS[4])
    z.frame('KM')
    z.frame()
    for _ in range(2):
        z.option()
    z.choose(1)
    assert 'SIDEWALK.AD4' in z.screen()
    z.out.clear()
    z.frame()
    assert {p for _,p,_ in z.out} == set(PORTS[6])
    z.press(' ')
    z.choose(0)
    assert z.val('dac.channels') == 0
    z.press(' ')
    z.press(' ')
    # The second PT3 decoder must rebuild its tables after DAC use.
    z.choose(0)
    z.choose(9)
    for _ in range(150):
        z.frame()
    assert any(c==1 and 8<=r<=10 and v for c,r,v in z.writes)
    z.press(' ')


def multichannel_wav():
    image = wav_disk()
    data = bytes((i*13 + i//4) & 255 for i in range(32724))
    for hz in (4000,8000):
        tracks = []
        for n in (2,4):
            path = BUILD/f'{n}ch.wav'
            with wave.open(str(path),'wb') as out:
                out.setparams((n,1,hz,0,'NONE',''))
                out.writeframes(data)
            tracks.append(path)
        disk, names = add_tracks(image, tracks)
        assert names == ['2CH.WAV','4CH.WAV']
        for profile,ports in PORTS.items():
            n = len(ports)
            z = start(profile, disk)
            assert z.val('playlist.count') == 3  # AD4, mono WAV and correct WAV layout
            z.press('O')
            assert f'PCM {n}ch' in z.screen() and str(hz) in z.screen()
            assert z.val('pcm.remain',2) == len(data)//n
            z.out.clear()
            z.frame()
            assert z.val('core.finished') and not z.val('playlist.bank')
            samples = [(t,p,v) for t,p,v in z.out if p!=0x7ffd]
            assert len(samples)==len(data)+n
            assert bytes(v for _,_,v in samples) == data + bytes([128])*n
            assert all(p==ports[j%n] for j,(_,p,_) in enumerate(samples))
            stamps = [t for t,_,_ in samples[:-n:n]]
            nominal = (443 if n==2 else 450) if hz==8000 else (891 if n==2 else 882)
            assert sum(np.diff(stamps)!=nominal) == 1
            z.press('P')
            assert 'Sidewalk' in z.screen() and z.val('playlist.valid')
            z.press(' ')

    # An existing mono-only disk must still drive the whole profile.
    legacy = bytearray(image)
    legacy[legacy.index(b'SIDEWALKAD4',0,2048)] = 1
    z = start(7, legacy)
    assert 'PCM 1ch' in z.screen()
    z.out.clear()
    z.frame('K')
    assert [p for _,p,_ in z.out] == list(PORTS[7])
    assert len({v for _,_,v in z.out}) == 1

    # Reject broken block alignment, byte rate, unsupported channels and
    # half a frame even when the file has been copied by a third-party tool.
    for offset in (32,28,22,40):
        damaged = bytearray(disk)
        pos = damaged.index(b'4CH     WAV',0,2048)
        start_byte = (damaged[pos+15]*16+damaged[pos+14])*256
        damaged[start_byte+offset] ^= 1
        if offset == 40:
            damaged[pos+11] ^= 1
        z = start(6, damaged)
        z.press('O')
        assert not z.val('playlist.valid') and 'Invalid file' in z.screen()
        assert z.val('core.pump',2) == z.labels['core.wait_frame']
        z.press('P')
        assert z.val('playlist.valid')
