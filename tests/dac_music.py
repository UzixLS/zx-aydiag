"""DAC music regression tests against samples emitted by the assembled Z80."""
import sys
import wave
from pathlib import Path

from machine import Menu, BUILD, Spectrum
import numpy as np

sys.path.insert(0, str(Path('tools').resolve()))
from add_music import add_tracks

PORTS = {
    4: (0xff0f,0xff4f), 5: (0xfffb,0xff4f),
    6: (0xff0f,0xff1f,0xff4f,0xff5f), 7: (0xfff1,0xfff3,0xfff9,0xfffb),
}


def wav_disk(keep_paso=False):
    """Test mixed playlists without bundling PCM in the release."""
    path = BUILD/'mono.wav'
    with wave.open(str(path), 'wb') as out:
        out.setparams((1,1,8000,0,'NONE',''))
        out.writeframes(bytes((i*71) & 255 for i in range(32724)))
    disk, names = add_tracks((BUILD/'main.trd').read_bytes(), [path])
    assert names == ['MONO.WAV']
    if not keep_paso:
        disk[disk.index(b'PASO    MOD',0,2048)] = 1
    disk[disk.index(b'TOXIC   MOD',0,2048)] = 1
    return disk


def start(profile, disk=None, period=70908):
    z = Spectrum(period=period)
    if disk is not None:
        z.mount(disk)
        z.mem[z.labels['disk_mode']] = 1
    z.dac_menu(profile)
    assert z.val('dac.channels') == 0
    z.choose(Menu.MUSIC)
    return z


def standalone_mod():
    from mod_music import reference
    data = Path('res/music/paso.mod').read_bytes()
    assert data not in (BUILD/'main.bin').read_bytes()
    rows = list(reference(data))
    quad = np.vstack(rows)
    stereo = quad.astype(int).reshape(-1,2,2).sum(axis=2)//2
    mono = stereo.sum(axis=1)//2
    assert np.all(np.std(quad,axis=0)>10)
    assert np.max(np.abs(np.corrcoef(quad.T)-np.eye(4))) < .25
    for profile,ports,want in [(0,(0xfffb,),mono),(4,PORTS[4],stereo),(6,PORTS[6],quad)]:
        z = start(profile)
        assert 'pleasure_to_paso' in z.screen() and 'MOD' in z.screen()
        assert z.val('playlist.valid')
        raw = bytearray()
        for i,row in enumerate(rows):
            if i < 2:
                lights = z.mem[0x5800+14*32+2:0x5800+14*32+28]
                assert [lights[j] for j in (0,7,14,21)] == [
                    0x20 if k in ((0,1,3),(0,2))[i] else 0x38 for k in range(4)]
            z.out.clear()
            z.frame()
            trace = [(p,v) for _,p,v in z.out if p!=0x7ffd]
            if i==len(rows)-1:
                assert z.val('core.finished') and not z.val('playlist.bank')
                assert trace[-len(ports):] == [(p,128) for p in ports]
                del trace[-len(ports):]
            assert len(trace) == len(row)*len(ports)
            assert all(p == ports[j%len(ports)] for j,(p,_) in enumerate(trace))
            raw.extend(v for _,v in trace)
        assert raw == want.astype(np.uint8).tobytes()
        z.press('!')
        assert not z.val('core.finished') and z.val('mod_player.row') == 0
        z.press(' ')
        assert z.val('core.state') == 1 and not z.val('dac.channels')
        assert z.mem[0x5b5c] == 16

    image = wav_disk(keep_paso=True)
    # Switching profiles in one run must repatch both outputs of each pair.
    z = start(4, image)
    z.press('P')
    assert 'MONO.WAV' in z.screen() and 'Ch 1' not in z.screen()
    z.out.clear()
    z.frame('K')
    assert [p for _,p,_ in z.out] == list(PORTS[4])
    z.frame('KM')
    z.frame()
    for _ in range(2):
        z.option()
    z.choose(Menu.MUSIC)
    assert 'PASO.MOD' in z.screen()
    z.out.clear()
    z.frame()
    assert {p for _,p,_ in z.out if p!=0x7ffd} == set(PORTS[6])
    z.press(' ')
    z.choose(Menu.GENERATOR)
    assert z.val('dac.channels') == 0
    z.press(' ')
    z.press(' ')
    # The second PT3 decoder must rebuild its tables after DAC use.
    z.choose(0)
    z.choose(Menu.MUSIC)
    for _ in range(150):
        z.frame()
    assert any(c==1 and 8<=r<=10 and v for c,r,v in z.writes)
    z.press(' ')


def multichannel_wav():
    image = wav_disk(keep_paso=True)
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
            assert z.val('playlist.count') == 3  # MOD, mono WAV and correct WAV layout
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
            assert 'PASO.MOD' in z.screen() and z.val('playlist.valid')
            z.press(' ')

    # An existing mono-only disk must still drive the whole profile.
    legacy = bytearray(image)
    legacy[legacy.index(b'PASO    MOD',0,2048)] = 1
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
