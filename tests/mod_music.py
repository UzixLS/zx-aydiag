"""Trace the Z80 MOD decoder, its DAC mixer and the two-bank disk path."""
from pathlib import Path
import struct
import wave

from machine import BUILD
from dac_music import PORTS, start
from add_music import add_tracks, check_mod, classify
import numpy as np


def reference(data):
    """Render the bundled songs independently in file channel order."""
    order = data[952:952+data[950]]
    offset = 1084 + 1024*(max(data[952:1080])+1)
    samples = [None]
    for i in range(31):
        n, _, vol, first, length = struct.unpack_from('>HBBHH',data,42+30*i)
        samples.append((np.frombuffer(data, np.int8, 2*n, offset), vol, first*2, length*2))
        offset += 2*n
    assert offset == len(data)
    voices = [None]*4
    speed = 6
    for pattern in order:
        for row in range(64):
            stop = False
            for lane in range(4):
                x = 1084 + pattern*1024 + row*16 + lane*4
                a,b,c,value = data[x:x+4]
                instrument = (a & 16) | c >> 4
                period = (a & 15)*256+b
                effect = c & 15
                if instrument:
                    pcm, vol, first, length = samples[instrument]
                    assert period
                    voices[lane] = [pcm, vol, first, length, 0, round(3546895*256/(4000*period))]
                if effect == 12 and voices[lane]:
                    voices[lane][1] = value
                elif effect == 15:
                    speed = value
                elif effect == 13:
                    stop = True
            audio = np.full((80*speed,4), 128, np.uint8)
            for lane, voice in enumerate(voices):
                if not voice:
                    continue
                pcm, vol, first, length, phase, pitch = voice
                indices = (phase+np.arange(len(audio))*pitch)//256
                if length > 2:
                    indices = np.where(indices < first, indices, first+(indices-first)%length)
                valid = indices < len(pcm)
                code = pcm[indices[valid]].astype(int)*((vol+4)//8)//8
                audio[valid,lane] = code+128
                voice[4] += len(audio)*pitch
            yield audio[:,[0,3,1,2]]
            if stop:
                break


def mod_music():
    disk = (BUILD/'main.trd').read_bytes()
    assert b'CV1     C' not in disk[:2048]
    z = start(6, disk)
    assert z.val('playlist.count') == 3
    for name, title, rows in [('paso', 'pleasure_to_paso', 384), ('toxic', 'criminal', 640)]:
        path = Path('res/music')/(name+'.mod')
        data = path.read_bytes()
        assert classify(path, data) == 'MD'
        assert data not in (BUILD/'main.bin').read_bytes()
        assert data not in (BUILD/'mod.bin').read_bytes()
        # Toxic crosses the 16K file bank boundary.
        assert bytes(z.mem.banks[0] + z.mem.banks[4])[:len(data)] == data
        assert title in z.screen() and ('MD1' if name == 'paso' else 'MD2') in z.screen()
        assert 'Ch 1   Ch 4   Ch 2   Ch 3' in z.screen()
        assert z.val('playlist.valid') and z.mem[0x5b5c] == 0x16
        rendered = []
        for i, expected in enumerate(reference(data)):
            z.out.clear()
            z.frame()
            raw = [(t,p,v) for t,p,v in z.out if p != 0x7ffd]
            if z.val('core.finished'):
                assert [(p,v) for _,p,v in raw[-4:]] == [(p,128) for p in PORTS[6]]
                del raw[-4:]
            assert all(p == PORTS[6][j%4] for j,(_,p,_) in enumerate(raw))
            assert set(np.diff([t for t,_,_ in raw[::4]])) == {887}
            samples = np.array([v for _,_,v in raw],np.uint8).reshape(-1,4)
            assert np.array_equal(samples, expected), (name,i)
            rendered.append(samples)
        assert len(rendered) == rows
        assert z.val('core.finished') == 1 and not z.val('playlist.bank')
        assert z.mem[0x5b5c] == 0x10 and not z.val('outputs.active_ports',2)
        assert title in z.screen()
        output = np.vstack(rendered).astype(int).reshape(-1,2,2).sum(axis=2)//2
        with wave.open(str(BUILD/(name+'.wav')),'wb') as wav:
            wav.setparams((2,1,4000,0,'NONE',''))
            wav.writeframes(output.astype(np.uint8).tobytes())
        if name == 'paso':
            quad = rendered[0]
            stereo = output[:len(quad)]
            assert np.all(quad[:,2] == 128)  # Ch 2 enters on the next row.
            assert min(np.ptp(rendered[1], axis=0)) > 0
        else:
            assert np.all(np.vstack(rendered[:64])[:,3] == 128)
            assert min(np.ptp(rendered[64], axis=0)) > 0
        z.press('P')
    assert 'Sidewalk' in z.screen() and 'Ch 1' not in z.screen()
    z.press('P')
    assert 'pleasure_to_paso' in z.screen() and 'Drums' not in z.screen()
    z.press(' ')

    # Check all mono, stereo and quad layouts, including the turbo delay paths.
    mono = stereo.sum(axis=1)//2
    for profile,ports in {0:(0xfffb,),1:(0xffdd,),3:(0xffdf,),**PORTS}.items():
        z = start(profile,disk)
        assert z.val('playlist.count') == (2 if len(ports)==1 else 3)
        for cpu, cycles in enumerate((876,887,896,1749,3500,6999)):
            z.mem[z.labels['cpu_index']] = cpu
            z.press('P')
            z.press('O')
            z.out.clear()
            z.frame()
            trace = [(t,p,v) for t,p,v in z.out if p!=0x7ffd]
            assert all(p==ports[j%len(ports)] for j,(_,p,_) in enumerate(trace))
            assert set(np.diff([t for t,_,_ in trace[::len(ports)]])) == {cycles}
            audio = np.array([v for _,_,v in trace])
            if len(ports)==1:
                assert np.array_equal(audio,mono)
            elif len(ports)==2:
                assert np.array_equal(audio,stereo.ravel())
            else:
                assert np.array_equal(audio,quad.ravel())
        z.frame('K')
        assert z.val('mod_mixer.remaining',2) == len(quad)-1
        z.frame('K')
        assert z.val('mod_mixer.remaining',2) == len(quad)-1
        z.frame('KM')
        assert z.val('core.state') == 1 and not z.val('playlist.bank')
        assert [(p,v) for _,p,v in z.out[-len(ports):]] == [(p,128) for p in ports]


def mod_files():
    disk = (BUILD/'main.trd').read_bytes()
    data = Path('res/music/paso.mod').read_bytes()
    pcm = data[1084+3*1024:]
    # Pattern 15 and the entire sample payload are in the second file bank.
    large = bytearray(data[:1084]+data[1084:2108]*16+pcm)
    large[950] = 1
    large[952] = 15
    large[1084+15*1024+16+2] = 11     # B00 ends the pass after two rows
    path = BUILD/'test.mod'
    path.write_bytes(large)
    image, names = add_tracks(disk,[path])
    assert names == ['MD3.C']
    slot = image.index(b'MD3     C',0,2048)
    image[slot:slot+9] = b'mdalt   c'
    start_byte = (image[slot+15]*16+image[slot+14])*256
    assert image[start_byte:start_byte+len(large)] == large
    z = start(0,image)
    z.press('O')
    assert 'mdalt' in z.screen() and z.val('playlist.valid')
    assert z.val('mod_player.speed') == 7
    assert bytes(z.mem.banks[6][4096:4096+112]) == pcm[:112]
    z.mem[z.labels['core.repeat']] = 1
    z.frame()
    z.frame()
    assert z.val('core.finished') and not z.val('playlist.bank')
    z.frame()
    assert z.val('playlist.valid') and z.val('mod_player.position') == 0
    z.press(' ')
    assert z.mem[0x5b5c] == 16

    # A sample can straddle the bank boundary, as can the four notes
    # of one row (pattern 14, row 60 starts at file offset 16380).
    for patterns in (14,15):
        split = bytearray(data[:1084]+data[1084:2108]*patterns+pcm)
        split[950] = 1
        split[952] = patterns-1
        if patterns == 15:
            pos = 1084+14*1024
            split[pos+16:pos+1024] = bytes(1008)
            split[16380:16396] = split[pos:pos+16]
        path.write_bytes(split)
        custom,_ = add_tracks(disk,[path])
        z = start(6,custom)
        z.press('O')
        assert z.val('playlist.valid')
        if patterns == 14:
            assert bytes(z.mem.banks[6][4096:4096+2672]) == pcm[:2672]
        else:
            for _ in range(60):
                z.frame()
            addr = z.labels['mod_player.notes']
            assert bytes(z.mem[addr:addr+16]) == split[16380:16396]
        z.press(' ')

    # Direct copies must also be safe when they bypass the PC importer.
    offset = 1084+15*1024
    for field, value in [(1080,b'FLT8'),(950,b'\0'),(952,b'\xff'),(42,b'\xff\xff'),
                         (44,b'\x01'),(45,b'A'),(46,b'\xff\xff'),(48,b'\0\x02'),
                         (offset,b'\x00\x01'),(offset+2,b'\x14\x47'),
                         (offset+18,b'\x0f\x7d')]:
        bad = bytearray(large)
        bad[field:field+len(value)] = value
        try:
            check_mod(bad)
            raise AssertionError(field)
        except ValueError:
            pass
        damaged = bytearray(image)
        damaged[start_byte:start_byte+len(bad)] = bad
        z = start(4,damaged)
        z.press('O')
        if field == offset+18:
            assert z.val('playlist.valid')
            z.frame()
        assert 'Invalid file' in z.screen() and not z.val('playlist.valid'), (field,z.screen())
        assert not z.val('outputs.active_ports',2) and not z.val('playlist.bank')
        assert z.val('core.pump',2) == z.labels['core.wait_frame']
        z.press('P')
        assert 'pleasure_to_paso' in z.screen() and z.val('playlist.valid')
        z.press(' ')

    for extension,prefix in [('wav',b'CV'),('mod',b'MD')]:
        try:
            classify(BUILD/('too-big.'+extension),bytes(32769))
            raise AssertionError(extension)
        except ValueError as exc:
            assert '32768' in str(exc)
        bad = image.copy()
        bad[slot:slot+2] = prefix
        struct.pack_into('<HB',bad,slot+11,32769,129)
        z = start(0,bad)
        z.press('O')
        assert not z.val('playlist.valid') and z.mem[0x5b5c] == 16
        z.press('P')
        assert 'pleasure_to_paso' in z.screen() and z.val('playlist.valid')
