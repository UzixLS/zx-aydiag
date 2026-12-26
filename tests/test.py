"""Headless integration checks. Only the disk BIOS and external hardware are mocked."""
import sys
from machine import Menu, BUILD, Root, Spectrum, saa_writes
from editors import saa_editor, dac_editor, ula_editor
from dac_music import standalone_mod, multichannel_wav, wav_disk
from rtttl import GRAVITY, rtttl_pitch, rtttl_songs, rtttl_files
from mod_music import mod_music, mod_files
from midi import (midi_uart, midi_parallel, midi_scenarios, midi_pan_stop, midi_manual,
                  midi_shutdown_errors,
                  midi_piano, midi_songs, midi_events_test, midi_bad_files)
from extra import themes, timing, live_edit, contention
from gs import gs_covox
from general import hardware_gs, gs_link, gs_ram, gs_synth
from piano import keyboards, dac_sound
from chips import chip_probes, chip_tones, chip_editors, chip_songs, chip_timing, chip_failures, conversion
from ay import probe_faults, mixer_guard, selector_scope, repeat_unavailable, signatures, extended_probe
from skoolkit import tap2sna
from skoolkit.snapshot import Snapshot


AY_BUS = Menu.BUS
AY_DEVICE, AY_STEREO, AY_REPEAT = range(12,15)


def finish(z, budget=150):
    for frame in range(budget):
        if z.val('core.finished'):
            return frame
        z.frame()
    raise AssertionError(z.screen())


def silent(z):
    for chip in z.psg[:z.chips]:
        assert not any(chip[8:11]), chip


def disk_help():
    disk = (BUILD/'main.trd').read_bytes()
    entries = [disk[p:p+16] for p in range(0, disk[0x8e4]*16, 16)]
    entry, = [e for e in entries if e[8:11] == b'TXT']
    assert entry[:8] == b'README  '
    start = (entry[15]*16 + entry[14])*256
    size = int.from_bytes(entry[11:13], 'little')
    source = (BUILD.parent/'docs'/'quick-reference.txt').read_text(encoding='ascii')
    assert disk[start:start+size] == source.replace('\n', '\r\n').encode('ascii')

    # Match the titles on the actual device screens, including shared tests.
    z = Spectrum()
    for device in range(z.val('core.split')):
        z.choose(device)
        assert z.val('core.count') <= 16
        expected = ['Music test', 'Sound test', 'Piano']
        if device != Root.MIDI:
            expected.append('Signal generator')
        if device not in (Root.MIDI, Root.GS):
            expected.append('Register editor')
        if device == Root.AY:
            expected += ['Auto test', 'Register test', 'Address test', 'TurboSound test',
                         'Channel comparison', 'Data bus test', 'Configuration']
        elif device == Root.GS:
            expected += ['Auto test', 'Data bus test', 'RAM test', 'Configuration']
        elif device == Root.MIDI:
            expected += ['Channel test', 'Manual control']
        elif device in (Root.TSFM, Root.SID, Root.OPL3):
            expected.append('Auto test')
        rows = z.screen().splitlines()
        assert [r.strip() for r in rows[5:5+z.val('core.split')]] == expected
        assert rows[22] == 'Q/A Move   SPACE Back   ENTER Go' and 'Back' not in rows[23]
        heading = rows[2].strip()
        section = source.split('\n'+heading+'\n', 1)[1].split('\n\n', 1)[0]
        for row in rows[5:5+z.val('core.split')]:
            assert row.strip() in section, (heading, row)
        z.press(' ')


def boot_read_errors(disk, basic, sector):
    """Fail each block of boot.B, then let the user retry from its start."""
    class FailedRead(Spectrum):
        def write_port(self, r, port, value, offset):
            if port & 255 == 0x37:
                self.reads.append((self.mem[0x5b5c], r[4]*16+r[5]))
                if len(self.reads) == fail:
                    # A partial read can advance the next-sector cursor.
                    self.place(0x5cf4, bytes([7,9]))
                    if trap:
                        # The TR-DOS/BASIC error path unwinds to ERR_SP.
                        self.mem.roms[1][0x3d15:0x3d1a] = bytes.fromhex('ED 7B 3D 5C C9')
                    else:
                        self.mem[0x5d0f] = 4
                    return
                assert not self.mem[0x5d0f]
            super().write_port(r, port, value, offset)

        def read_port(self, r, port):
            if port == 0xbffe and len(self.reads) == fail:
                assert 'Disk error' in self.screen() and 'ENTER' in self.screen()
                self.polls += 1
                assert self.polls <= 3
                self.mem.roms[1][0x3d15] = 0xc9
                # Ignore Enter held from BASIC until it is released.
                if self.polls in (1, 3):
                    return 0xfe
            return super().read_port(r, port)

    for fail in (1, 2, 3):
        for trap in (False, True):
            z = FailedRead(load=False)
            z.mount(disk)
            z.reads, z.polls = [], 0
            z.place(0x5d3b, basic)
            z.place(0x5c3d, bytes([0x42,0x5e]))
            z.place(0x5cf4, bytes([sector%16,sector//16]))
            z.r[24] = int.from_bytes(basic[19:21], 'little')
            z.until('core.loop')
            assert z.polls == 3 and len(z.reads) == fail+3
            assert z.reads[-3] == (0x16,sector) and [b for b,_ in z.reads[-2:]] == [0x11,0x17]
            assert bytes(z.mem[0x5c3d:0x5c3f]) == bytes([0x42,0x5e])
            assert z.val('disk_mode') and 'MIDI OUT' in z.screen()
            z.choose(Root.MIDI)
            z.choose(Menu.MUSIC)
            assert 'BLUES2.MID' in z.screen() and z.val('playlist.valid')


def boot():
    # Simulate the tape load with the 128 ROM, including the BASIC autostart.
    ref = Spectrum()
    pc = ref.labels['main']
    end = ref.labels['music_end']
    tap2sna.main(['-c', 'machine=128', '-s', str(pc), 'build/main.tap', 'build/loaded.z80'])
    tape = Snapshot.get('build/loaded.z80')
    assert tape.pc == pc
    sna = (BUILD/'main.sna').read_bytes()
    assert len(sna) == 131103 and int.from_bytes(sna[49179:49181], 'little') == pc
    assert sna[49181] == 16
    for snapshot in (Snapshot.get('build/main.sna'),tape):
        z = Spectrum(load=False)
        ram = snapshot.ram(-1)
        for bank in range(8):
            z.mem.banks[bank][:] = bytes(ram[bank*16384:(bank+1)*16384])
        for bank,asset in [(4,BUILD.parent/'res/music/paso.mod'), (6,BUILD/'mod.bin'),
                           (1,BUILD/'midi.bin'), (7,BUILD/'chips.bin')]:
            data = asset.read_bytes()
            assert bytes(z.mem.banks[bank][:len(data)]) == data
        song = (BUILD.parent/'res/music/blues2.mid').read_bytes()
        assert bytes(z.mem.banks[3]) == song[:16384]
        tail = z.labels['midi_tail'] - 0xc000
        assert tail % 256 == 0 and tail > z.labels['embedded_size']
        assert bytes(z.mem.banks[4][tail:tail+len(song)-16384]) == song[16384:]
        z.r[24] = pc
        z.until('core.loop')
        assert z.screen() == ref.screen() and z.mem[0xc000:end] == ref.mem[0xc000:end]
        z.choose(Root.MIDI)
        z.choose(Menu.MUSIC)
        assert 'Blues2' in z.screen() and z.val('smf.position',2) > 22
        z.press(' ')
        z.press(' ')

        for profile in (0,4,6):
            z.dac_menu(profile)
            z.choose(Menu.MUSIC)
            assert 'pleasure_to_paso' in z.screen() and z.val('playlist.valid')
            z.frame()
            assert z.val('mod_player.row') == 1
            z.press(' ')
            z.press(' ')
            assert z.mem[0x5b5c] == 16
        z.choose(Root.AY)
        z.choose(Menu.MUSIC)
        for _ in range(150):
            z.frame()
        assert any(c==1 and 8<=r<=10 and v for c,r,v in z.writes)

    # Execute the machine code in boot.B. Emulate the sector read at #3D13.
    disk = (BUILD/'main.trd').read_bytes()
    assert disk[:9] == b'boot    B'
    offset = (disk[15]*16+disk[14])*256
    size = int.from_bytes(disk[11:13], 'little')
    basic = disk[offset:offset+size]
    assert basic[:2] == bytes([0,10]) and disk[offset+size:offset+size+4] == b'\x80\xaa\x0a\x00'
    z = Spectrum(load=False)
    z.place(0x5d3b, basic)
    # TR-DOS counts five extra bytes, then reads a tail sector even
    # for an empty remainder. At 251 bytes this used to skip main.bin.
    sector = offset//256 + (size+5)//256 + 1
    assert sector == offset//256 + 1 and disk[sector*256:sector*256+256] == (BUILD/'main.bin').read_bytes()[:256]
    boot_read_errors(disk, basic, sector)
    z.place(0x5cf4, [sector%16,sector//16])
    z.r[24] = int.from_bytes(basic[19:21], 'little')
    assert z.r[24] == 0x5d3b+basic.index(0xf3)
    for i, name, file in [(16, b'LYRAII8 PT3', 'lyraii8'), (32, b'LYRA8MIXTS ', 'lyra8mix')]:
        assert disk[i:i+11] == name
        pos = (disk[i+15]*16+disk[i+14])*256
        length = int.from_bytes(disk[i+11:i+13], 'little')
        assert disk[pos:pos+length] == (BUILD.parent/'res'/'music'/(file+'.pt3')).read_bytes()
    # Move one directory entry so loading by sector adjacency cannot pass.
    disk = bytearray(disk)
    disk[1024:1040], disk[16:32] = disk[16:32], bytes([1])*16
    disk[1040:1056] = disk[32:48]
    disk[32:48] = bytes([1])*16
    z.mount(disk)
    z.until('core.loop')
    assert z.screen() == ref.screen() and z.val('disk_mode') == 1
    player = (BUILD/'mod.bin').read_bytes()
    assert bytes(z.mem.banks[6][:len(player)]) == player
    chips = (BUILD/'chips.bin').read_bytes()
    assert bytes(z.mem.banks[7][:len(chips)]) == chips
    midi = (BUILD/'midi.bin').read_bytes()
    assert bytes(z.mem.banks[1][:len(midi)]) == midi
    z.choose(Root.MIDI)
    z.choose(Menu.MUSIC)
    assert 'BLUES2.MID' in z.screen() and z.val('playlist.valid')
    z.press(' ')
    z.press(' ')
    z.dac_menu(0)
    z.choose(Menu.MUSIC)
    z.frame()
    assert 'PASO.MOD' in z.screen() and z.val('mod_player.row') == 1
    z.press(' ')
    z.press(' ')
    slot = disk[0x8e4]*16
    for i, chips, name, title in [(1024, 1, 'LYRAII8.PT3', 'LyraII8 (1991)'), (1040, 2, 'LYRA8MIX.TS', 'LYRA II part 8')]:
        z.chips = chips
        z.disk[slot:slot+16] = z.disk[i:i+16]
        z.disk[slot:slot+8] = b'Live Set'
        z.disk[slot+8:slot+11] = z.disk[i+8:i+11].lower()
        z.choose(0)
        z.choose(Menu.MUSIC)
        assert title in z.screen() and 'Ziutek' in z.screen(), z.screen()
        assert z.val('playlist.count') == 2
        assert z.val('playlist.valid')
        z.press('P')
        assert name in z.screen()
        z.press('O')
        assert 'Live Set.' + name.split('.')[1].lower() in z.screen()
        for _ in range(100):
            z.frame()
        z.press(' ')
        z.press(' ')
        z.disk[slot] = 1
    z.disk[1040] = 1
    z.choose(0)
    z.choose(Menu.MUSIC)
    assert 'No matching' in z.screen()
    z.press(' ')
    silent(z)


def navigation():
    for keys in [('Q','A','O','P','!',' '), ('^7','^6','^5','^8','!','^0'),
                 ('9','8','6','7','0','M')]:
        z = Spectrum()
        up,down,left,right,act,back = keys
        assert 'DAY' in z.screen() and z.val('theme.index') == 0
        z.press(down)
        assert z.val('core.selected') == 1
        assert z.mem[0x5800+5*32+2] == 0x38 and z.mem[0x5800+6*32+2] == 15
        z.press(right)
        assert z.val('core.selected') == Root.EXIT
        z.press(up)
        z.press(act)
        assert z.val('theme.index') == 1 and z.val('core.selected') == Root.THEME
        assert 'NIGHT' in z.screen() and z.mem[0x5800+(6+Root.THEME)*32+2] == 0x28
        z.press(left)
        z.press(act)
        assert z.val('core.state') == 1
        z.press(back)
        assert z.val('core.state') == 0 and z.val('theme.index') == 1
        assert all(not val & 24 for _, p, val in z.out if p & 255 == 254)
    z = Spectrum()
    for i in range(14):
        z.frame('A')
        assert z.val('core.selected') == 1+(i>=11)+(i>=13)
    z.frame()
    z.press('O')
    z.press('!')
    z.press('^ ')
    assert z.val('core.state') == 0
    z = Spectrum(binary='test')
    dummy = Root.THEME  # Extra registry entry before the root options.
    z.choose(dummy)
    assert 'Ports' not in z.screen()
    z.press("P")
    assert z.val("core.selected") == 16
    z.press("O")
    assert z.val("core.selected") == 0
    z.choose(0)
    assert 'TEST DEVICE' in z.screen()
    z.press(' ')
    z.press(' ')
    assert z.val('core.selected') == dummy


def registers():
    for n, fault, active, fail in ((0,None,0,True), (1,None,1,False), (2,None,3,False),
                                  (2,'stuck',3,True), (2,'alias',3,True), (2,'missing',1,False)):
        z = Spectrum(n,fault)
        z.choose(0)
        z.choose(Menu.AUTO)
        finish(z)
        assert z.val('ay.active') == active
        assert bool(z.val('check.errors',2)) == fail, z.screen()
        assert ('FIRST ERROR' if fail else 'PASS') in z.screen()
        assert z.val('check.passes',2) == 1
        if active:
            assert ('TURBOSOUND' if active == 3 else 'ADDRESSES') in z.screen()
        if fault == 'stuck':
            assert z.val('check.badreg') == 4 and z.val('check.delta') == 1
        if active and not fail:
            a = z.labels['check.results']
            assert all(v == 1 for v in z.mem[a:a+14*active.bit_count()])
        for chip,r,v in z.writes:
            assert r < 14
            if r == 7 and fault != 'missing':
                assert v & 192 == (64 << chip)
        silent(z)
    for n,fault in [(1,None),(2,'missing')]:
        z = Spectrum(n,fault)
        z.choose(0)
        z.choose(AY_DEVICE)
        z.choose(AY_DEVICE)
        z.choose(Menu.AUTO)
        finish(z)
        assert z.val('check.errors',2) > 0
    for kind in (Menu.CONFIG, Menu.REGISTERS, Menu.ADDRESS, Menu.TURBOSOUND):
        z = Spectrum()
        z.choose(0)
        z.choose(kind)
        finish(z)
        assert not z.val('check.errors',2)
        z.mem[0x4101] = 123
        z.press('!')
        finish(z)
        assert z.mem[0x4101] == 123 and z.val('check.passes',2) == 1
    z = Spectrum(2,'stuck')
    z.choose(0)
    z.choose(AY_REPEAT)
    z.choose(Menu.REGISTERS)
    finish(z)
    n = z.val('check.errors',2)
    z.frame()
    finish(z)
    assert z.val('check.errors',2) == 2*n and z.val('check.passes',2) == 2
    z.press(' ')
    assert 'FIRST ERROR' not in z.screen()
    z.choose(Menu.REGISTERS)
    assert z.val('check.passes',2) == 0
    z.press(' ')
    silent(z)


def families():
    for chips, ym, types in [(0,set(),[0,0]),(1,set(),[1,0]),(1,{0},[2,0]),
                             (2,{0},[2,1]),(2,{1},[1,2]),(2,{0,1},[2,2])]:
        z = Spectrum(chips)
        z.yamaha = ym
        for i in range(chips):
            for r in (1,3,5):
                z.psg[i][r] = r + (128 if i in ym else 0)
        z.choose(0)
        z.choose(Menu.CONFIG)
        for i,t in enumerate(types):
            assert z.mem[z.labels['model.types']+i] == t
            assert ['-', 'AY-3-891x','YM2149'][t] in z.screen().splitlines()[8+i]
            if t:
                for r in (1,3,5):
                    assert z.psg[i][r] == r + (128 if i in ym else 0)
        assert not any(r>=14 for _,r,_ in z.writes)
    z = Spectrum(1, lambda op,c,r,v:v|32 if r==3 and op=='read' else v)
    z.choose(0)
    z.choose(Menu.CONFIG)
    assert 'UNKNOWN' in z.screen()
    for repeat in (False, True):
        z = Spectrum()
        z.choose(0)
        if repeat:
            z.choose(AY_REPEAT)
        z.choose(Menu.CONFIG)
        z.fault = 'missing'
        z.yamaha = {0}
        if repeat:
            z.frame()
            z.frame()
            assert z.val('check.errors', 2)
        else:
            z.press('!')
        assert z.screen().splitlines()[8][7:16].strip() == 'YM2149'
        assert z.screen().splitlines()[9][7:16].strip() == '-'



def bus_phases():
    regs = (0,2,4,11,12)
    patterns = [0,255,85,170] + [1<<i for i in range(8)] + [255^(1<<i) for i in range(8)]
    for chips in (1,2):
        z = Spectrum(chips)
        z.choose(Root.AY)
        assert z.val('core.split') == 12 and 'I/O stress' not in z.screen()
        assert z.screen().count('Data bus test') == 1
        for _ in range(AY_BUS):
            z.press('A')
        z.frame('!')  # Probe has finished. Capture only the test transactions.
        events = []
        faults = set()

        def trace(op,chip,reg,value):
            if reg not in regs:
                return value
            events.append((op,chip,reg,value))
            if chip == 0 and op not in faults:
                if op == 'write' and (reg,value) == (4,255):
                    faults.add(op)
                    return value ^ 8
                if op == 'read' and (reg,value) == (0,0x3c):
                    faults.add(op)
                    return value ^ 32
            return value

        z.fault = trace
        for chip in range(chips):
            assert f'PSG {chip+1}  FIXED' in z.screen()
            for _ in range(5):
                z.frame()
        assert [(chip,r,v) for _,chip,r,v in events[::3]] == [
            (chip,r,v) for chip in range(chips) for r in regs for v in patterns]
        assert faults == {'write'} and z.val('check.errors',2) == 2
        assert z.val('check.passes',2) == 0
        assert 'RANDOM' in z.screen().splitlines()[11]
        assert 'FIXED' in z.screen().splitlines()[16]
        assert finish(z,550) == 256*chips
        assert len(events) == 3*4196*chips
        for w,r1,r2 in zip(events[::3],events[1::3],events[2::3]):
            assert (w[0],r1[0],r2[0]) == ('write','read','read')
            assert w[1:3] == r1[1:3] == r2[1:3]
        assert [chip for _,chip,_,_ in events[300*chips::3]] == [
            chip for chip in range(chips) for _ in range(4096)]
        assert faults == {'write','read'} and z.val('check.errors',2) == 3
        assert z.val('check.passes',2) == 1
        assert z.val('check.badreg') == 4 and z.val('check.delta') == 8
        assert z.val('bus.lines',4) >> 16 == 0x2028
        assert 'FIXED' in z.screen().splitlines()[16]
        assert f'PSG {chips}  RANDOM' in z.screen() and '256 / 256' in z.screen()
        z.fault = None
        z.press('!')
        assert 'FIXED' in z.screen() and 'FIRST ERROR' not in z.screen()
        assert not z.val('check.errors',2) and not z.val('check.passes',2)
        assert z.val('bus.lines',4) >> 16 == 0
        finish(z,550)
        assert 'PASS' in z.screen() and z.val('check.passes',2) == 1
        z.press(' ')
        assert z.val('core.selected') == AY_BUS
        silent(z)


def bus():
    for line in range(8):
        mask = 1 << line
        for high in (0,1):
            def stuck(op, chip, reg, value):
                return value | mask if high else value & ~mask
            z = Spectrum(1, stuck)
            z.choose(0)
            z.choose(AY_BUS)
            finish(z,550)
            assert z.val('ay.detected') == 0
            assert z.val('bus.lines', 4) >> 16 == mask
            assert z.screen().splitlines()[5][9+7-line] == str(high)
            assert z.val('check.delta') == mask
            assert not any(reg >= 14 for _, reg, _ in z.writes)
    for op, errors, retry in [('read',1,32), ('write',2,0)]:
        z = Spectrum()
        z.choose(0)
        z.choose(AY_REPEAT)
        z.choose(AY_BUS)
        count = 0

        def transient(action, chip, reg, value):
            nonlocal count
            if action == op and chip == 1 and reg in (0, 2, 4, 11, 12):
                count += 1
                if count == 3043:
                    return value ^ 32
            return value
        z.fault = transient
        finish(z, 550)
        assert z.val('check.errors', 2) == errors
        assert z.val('check.badchip') == 2 and z.val('check.delta') == 32
        assert z.mem[z.labels['bus.lines']+7] == retry
        assert '++!+++++' in z.screen()
        assert 'RANDOM' in z.screen().splitlines()[16]
        seed = z.val('bus.seed',2)
        # A sentinel outside all changed fields detects full clears on repeat.
        z.mem[0x4101] = 123
        z.frame()
        assert 'FIXED' in z.screen().splitlines()[11]
        assert z.val('bus.seed',2) == seed
        finish(z, 550)
        assert z.val('bus.seed',2) not in (1,seed)
        assert z.mem[z.labels['bus.lines']+7] == retry
        assert 'RANDOM' in z.screen().splitlines()[16]
        assert z.val('check.errors', 2) == errors and z.val('check.passes', 2) == 2
        assert z.mem[0x4101] == 123 and 'FIRST ERROR' in z.screen()
        z.press(' ')
        silent(z)

    # No readback fills the counter rapidly. Saturation must preserve the
    # original error even when another combined pass starts.
    z = Spectrum(0)
    z.choose(Root.AY)
    z.choose(AY_REPEAT)
    z.choose(AY_BUS)
    for _ in range(5):
        finish(z,550)
        z.frame()
    assert z.val('check.errors',2) == 65535 and z.val('check.badpass',2) == 1
    assert 'Check PSG / bus readback' in z.screen()
    for frames in (1,22,300):
        for _ in range(frames):
            z.frame()
        z.press(' ')
        assert z.val('core.state') == 1 and z.val('core.selected') == AY_BUS
        z.choose(AY_BUS)
    z.press(' ')


def bus_colours():
    for night in (False, True):
        z = Spectrum()
        if night:
            z.choose(Root.THEME)
        z.choose(Root.AY)
        z.option(2)
        z.choose(Menu.BUS)
        green, red, yellow = [z.val('theme.current.'+role) for role in ('success','error','warning')]

        def cells():
            return [z.mem[0x5800+(5+chip)*32+9+col] for chip,col in [(0,0),(1,7),(0,7),(1,0)]]

        finish(z,550)
        assert cells() == [green]*4
        for faulty, result in [((128,1),[red,red]), ((0,0),[yellow,yellow]),
                               ((128,0),[red,yellow]), ((0,1),[yellow,red])]:
            before = cells()
            z.frame()
            assert cells() == before
            masks = list(faulty)

            def once(action,chip,reg,value):
                if action == 'read' and masks[chip]:
                    value ^= masks[chip]
                    masks[chip] = 0
                return value
            z.fault = once
            z.frame()
            if faulty[0]:
                assert cells()[0] == red
            finish(z,550)
            assert cells() == result+[green,green]
        assert z.val('check.errors',2) == 4 and z.val('check.badpass',2) == 2
        z.press(' ')
        z.choose(Menu.BUS)
        finish(z,550)
        assert cells() == [green]*4


def manual():
    z = Spectrum()
    z.choose(0)
    z.choose(Menu.EDITOR)
    z.press('P')
    assert z.psg[0][0] == 1 and 'R0    01   01    00000001' in z.screen()
    z.press('!')
    z.press('!')
    z.press('P')
    assert z.psg[0][0] == 17
    for hex_digits in ('A0', '6F', 'BB', '39', 'DE', 'C8', '74', '52', '11'):
        z.press('!')
        previous = len(z.writes)
        z.press(hex_digits[0])
        assert len(z.writes) == previous
        z.press(hex_digits[1])
        assert z.psg[0][0] == int(hex_digits, 16)
    z.press('!')
    z.press('F')
    z.press('Q')
    assert z.psg[0][0] == 17 and not z.val('hex_mode')
    z.press('Q')
    z.press('P')
    for _ in range(16):
        z.press('A')
    z.press('P')
    assert z.psg[1][15] == 16
    z.press('Q')
    z.press('P')
    assert z.psg[1][14] == 16
    z.press(' ')
    z.choose(Menu.GENERATOR)
    assert 'STOPPED' in z.screen()
    z.press('!')
    assert z.psg[0][8] == 10 and z.psg[0][7] == 0x7e
    z.press('P')
    z.press('A')
    z.press('P')
    assert z.psg[1][9] == 10 and not any(z.psg[0][8:11])
    for _ in range(5):
        z.press('A')
    z.press('P')
    assert z.psg[1][9] == 16
    z.press('A')
    z.press('A')
    for _ in range(10):
        z.press('O')
    for _ in range(16):
        z.press('P')
    assert {v for c,r,v in z.writes if c == 1 and r == 13} == set(range(16))
    z.press(' ')
    silent(z)


    z.choose(Menu.GENERATOR)
    for i in range(5,15):
        assert z.screen().splitlines()[i][18] != ' '
    for _ in range(9):
        z.press('A')
    z.press('O')
    for _ in range(7):
        z.press('Q')
    z.press('P')
    assert z.val('tone.period', 2) == 352
    for _ in range(40):
        z.press('P')
    assert z.val('tone.period', 2) == 4095
    for _ in range(42):
        z.press('O')
    assert z.val('tone.period', 2) == 0
    assert z.screen().splitlines()[7][18:23] == '0    '


def listening():
    for wiring,order in ((0,[0,2,1]),(1,[0,1,2])):
        for kind in (Menu.SOUND,Menu.COMPARE):
            z = Spectrum()
            z.choose(0)
            if wiring:
                z.choose(AY_STEREO)
            z.choose(kind)
            seen = []
            levels = set()
            pitches = set()
            for _ in range(2200):
                if z.val('core.finished'):
                    break
                state = (z.val('listen.which'), z.val('listen.stage'), z.val('tone.channel'))
                if not seen or seen[-1] != state:
                    seen.append(state)
                chip, stage, c = state
                assert not any(z.psg[chip^1][8:11])
                assert (z.psg[chip][7] & 63) == (63 ^ ((8 if stage==1 else 1)<<c))
                if stage == 2:
                    assert z.psg[chip][8+c] == 16
                if stage == 3:
                    levels.add(z.psg[chip][8+c])
                if stage == 4:
                    pitches.add(int.from_bytes(z.psg[chip][2*c:2*c+2], 'little'))
                z.frame()
            assert z.val('core.finished')
            if kind == Menu.SOUND:
                assert seen == [(i,s,c) for i in range(2) for s in range(5) for c in order]
                assert levels == set(range(16)) and len(pitches) == 60
            else:
                assert seen == [(i,0,c) for c in order for i in range(2)]
            silent(z)


def music():
    for n, name in [(1,'LyraII8 (1991)'), (2,'LYRA II part 8 (2009)')]:
        z = Spectrum(n)
        z.choose(0)
        z.choose(Menu.MUSIC)
        assert name in z.screen()
        length = finish(z,13000)
        assert length > 5000
        active = {(c,r) for c,r,v in z.writes if 8 <= r <= 10 and v}
        assert active == {(c,r) for c in range(n) for r in range(8,11)}
        assert all(r < 14 for _,r,_ in z.writes)
        assert all(v & 192 == (64 << c) for c,r,v in z.writes if r == 7)
        silent(z)


def pt3_contexts():
    # Mix two different note tables, then compare both PSG streams against
    # playing the parts separately. Exercise DDS in the same RAM beforehand.
    from skoolkit.ccmiosimulator import CCMIOSimulator
    song = bytearray((BUILD.parent/'res'/'music'/'lyra8mix.pt3').read_bytes())
    split = int.from_bytes(song[-12:-10], 'little')
    song[split+99] = (song[99]+1) % 4
    def trace(chips, module):
        z = Spectrum(chips, simulator=CCMIOSimulator)
        z.dac_menu(0)
        z.choose(Menu.GENERATOR)
        z.press('!')
        z.press(' ')
        z.press(' ')
        z.place(z.labels['dual_song' if chips == 2 else 'single_song'], module)
        z.choose(Root.AY)
        z.choose(Menu.MUSIC)
        z.writes.clear()
        for _ in range(512):
            z.until('music.step')
            start = z.r[25]
            z.until('core.loop')
            assert z.r[25]-start < 65000
        return [[(r,v & 63 if r == 7 else v) for c,r,v in z.writes if c == i]
                for i in range(chips)]
    pair = trace(2, song)
    assert pair[0] != pair[1]
    assert pair == trace(1, song[:split]) + trace(1, song[split:-16])


def saa():
    # The same Z80 player must drive both interfaces, including the TRD path.
    for pro in (False,True):
        z = Spectrum(tsfm_pro=pro)
        if pro:
            z.mount((BUILD/'main.trd').read_bytes())
            z.mem[z.labels['disk_mode']] = 1
            z.choose(Root.THEME)
        z.out.clear()
        z.choose(Root.SAA)
        assert 'Device          SAM #xxFF' in z.screen() and 'Repeat' in z.screen()
        assert 'Ports           #01FF #00FF' in z.screen()
        if pro:
            z.option()
            assert 'Device          TSFM Pro' in z.screen()
            assert 'Ports           #FFFD #BFFD' in z.screen()
        z.choose(Menu.GENERATOR)
        assert 'Ports' not in z.screen() and 'Device' not in z.screen()
        assert not z.out
        z.press('!')
        assert z.saa_selected == pro
        z.press('P')
        z.press('!')
        assert (1,0x99) in saa_writes(z,pro)
        z.out.clear()
        z.press(' ')
        assert not z.out
        z.choose(Menu.SOUND)
        finish(z,510)
        assert [(r,v) for r,v in saa_writes(z,pro) if r<6 and v] == [
            (r, v) for r in range(6) for v in (9,144)]
        z.press(' ')
        z.out.clear()
        z.choose(Menu.MUSIC)
        assert finish(z,7000) > 4000
        writes = saa_writes(z,pro)
        assert {r for r,v in writes if r<6 and v} == set(range(6))
        if pro:
            assert writes == reference
        else:
            reference = writes
        z.press(' ')
        assert z.val('core.state') == 1
        z.out.clear()
        z.choose(Menu.GENERATOR)
        for _ in range(7):
            z.press('A')
        z.press('!')
        assert not z.out and 'Spacing' in z.screen()
        z.press('!')
        for _ in range(60):
            z.frame()
        z.press(' ')
        assert len({v for r,v in saa_writes(z,pro) if r==9}) == 2
        z.press(' ')
        z.press(' ')
        z.choose(Root.SAA)
        assert z.val('saa.device') == pro
        z.out.clear()
        z.choose(Menu.MUSIC)
        z.press(' ')
        saa_writes(z,pro)
        z.option(1)  # Repeat starts a fresh SAA session on each pass.
        z.out.clear()
        z.choose(Menu.SOUND)
        finish(z,510)
        saa_writes(z,pro)
        z.out.clear()
        z.frame()
        assert z.saa_selected == pro
        z.press(' ')
        saa_writes(z,pro)
        z.option(1)
        if pro:
            z.out.clear()
            z.option()
            assert 'Ports           #01FF #00FF' in z.screen() and not z.out
            z.choose(Menu.SOUND)
            z.press(' ')
            saa_writes(z,False)
        z.press(' ')
        z.choose(Root.AY)
        z.choose(Menu.REGISTERS)
        finish(z)
        assert z.writes and z.val('check.errors',2) == 0


def saa_meters():
    from skoolkit.ccmiosimulator import CCMIOSimulator
    for night in (False,True):
        z = Spectrum(simulator=CCMIOSimulator, tsfm_pro=True)
        if night:
            z.choose(Root.THEME)
            z.mount((BUILD/'main.trd').read_bytes())
            z.mem[z.labels['disk_mode']] = 1
        z.choose(Root.SAA)
        if night:
            z.option()
        z.choose(Menu.MUSIC)
        rows = z.screen().splitlines()
        assert ('TSFM Pro' if night else 'SAM #xxFF') in rows[5]
        assert 'LEFT' in rows[7] and 'RIGHT' in rows[7]
        assert [rows[r][15] for r in range(9,20,2)] == list('ABCDEF')

        def verify(levels, tone, noise):
            for i,packed in enumerate(levels):
                row = 9+2*i
                attr = 0x5800+row*32
                bitmap = 0x4000+(row//8)*2048+(row%8)*32
                for column,mask in ((13,tone),(17,noise)):
                    active = (0x04 if night else 0x20)
                    blank = (0 if night else 0x3f)
                    assert z.mem[attr+column] == (active if mask&(1<<i) else blank)
                for value,col,step,half,ink in [(packed&15,10,-1,6,0x45),(packed>>4,20,1,96,6)]:
                    for j in range(8):
                        x = col+step*j
                        expected = 0x66 if value>=2*j+2 else half if value==2*j+1 else 0
                        assert z.mem[attr+x] == (ink if night else 0x39)
                        assert z.mem[bitmap+x+256] == expected

        # Exercise every amplitude pair and both kinds of source.
        image = z.labels['etracker.image']
        for n in range(16):
            z.until('saa_view.update')
            packed = [(n+i)%16 | (((15-n+i)%16)<<4) for i in range(6)]
            z.place(image,packed)
            z.place(image+20,[0x15,0x26])
            z.until('core.loop')
            verify(packed,0x15,0x26)
            if n in (0,15):
                row = z.screen().splitlines()[9]
                assert row[1]+row[29] == f'{n:X}{15-n:X}'
        z.press(' ')
        z.choose(Menu.MUSIC)
        # Even with screen contention the decoder, writes and painting
        # must finish before the next interrupt on a stock 128K.
        for frame in range(5900):
            z.until('saa.play')
            t = z.r[25]
            z.until('core.loop')
            if z.val('core.finished'):
                break
            assert z.r[25]-t < 66500
            if frame%97==0:
                verify(z.mem[image:image+6],z.mem[image+20],z.mem[image+21])
        assert z.val('core.finished')
        verify(bytes(6),0,0)
        z.press(' ')


def etracker_groups():
    # Again begins with rests. No initial pitch should depend on ROM #0000.
    traces = []
    for byte in (0x00, 0xf3):
        z = Spectrum()
        z.choose(Root.SAA)
        z.mem.roms[1][0] = byte
        z.out.clear()
        z.choose(Menu.MUSIC)
        z.press(' ')
        traces.append(saa_writes(z, False))
    assert traces[0] == traces[1]

    for channel in range(6):
        z = Spectrum(tsfm_pro=True)
        z.choose(Root.SAA)
        pro = bool(channel % 2)
        if pro:
            z.option()
        for _ in range(z.val('core.selected')):
            z.press('Q')
        z.out.clear()
        z.frame('!')
        # Substitute one row after INIT. Only one track requests envelope
        # and extended noise. All six pause before the first note.
        for i in range(6):
            address = 0xff60 + 4*i
            track = z.labels[f'etracker.str_channel_{i}'] + z.labels['etracker.ch_ptr_track']
            z.place(track, address.to_bytes(2, 'little'))
            z.place(address, b'\x22\x10\xd9' if channel == i else b'\xd9')
        z.frame()
        z.press(' ')
        writes = saa_writes(z, pro)
        assert [(r,v) for r,v in writes if v and r in (0x18,0x19,0x16)] == [
            (0x18 + channel//3, 0x96), (0x16, 3 << (4*(channel//3)))]


def playlists():
    for device, entry in [(Root.ULA,b'GRAVITY RTT'),(Root.DAC,b'MONO    WAV'),(Root.SAA,b'AGAIN   ETC')]:
        z = Spectrum()
        z.mount(wav_disk())
        z.mem[z.labels['disk_mode']] = 1
        z.choose(device)
        first = z.disk.index(entry,0,2048)
        slot = z.disk[0x8e4]*16
        z.disk[slot:slot+16] = z.disk[first:first+16]
        z.disk[slot:slot+8] = b'New song'
        z.out.clear()
        z.choose(Menu.MUSIC)
        assert z.val('playlist.valid') and z.val('playlist.count') == (3 if device == Root.ULA else 2)
        if device == Root.DAC:
            z.frame()
            samples = [e for e in z.out if e[1]==0xfffb]
            assert bytes(v for _,_,v in samples[1:-1]) == (BUILD/'mono.wav').read_bytes()[44:]
            delta = [b[0]-a[0] for a,b in zip(samples[1:-2],samples[2:-1])]
            assert delta.count(442)==len(delta)-1 and max(delta)<650
            assert samples[-1][2] == 128
            assert [v for _,p,v in z.out if p==0x7ffd] == [20,16]*2
            assert z.val('core.finished')
        z.press('O')  # Wrap to the appended entry.
        assert 'New song.'+entry[8:].decode() in z.screen()
        assert z.val('playlist.valid')
        z.press(' ')
        assert not z.val('synth.running')
    z = Spectrum()
    z.mount((BUILD/'main.trd').read_bytes())
    z.mem[z.labels['disk_mode']] = 1
    i = z.disk.index(b'GRAVITY RTT',0,2048)
    start = (z.disk[i+15]*16+z.disk[i+14])*256
    tune = b'test:d=4,o=5,b=120:a4,8p,8c#6.,16d.6'
    z.disk[start:start+len(tune)+1] = tune + bytes([0])
    z.choose(Root.ULA)
    z.option()  # Load a replacement RTTTL on Tape Out.
    z.out.clear()
    z.choose(Menu.MUSIC)
    assert {v for _,p,v in z.out if p & 255 == 254} == {7, 15}
    assert z.val('synth.actual',2)==440
    n = z.val('synth.duration',2)+280
    assert 7050 < n < 7120
    z.frame()
    assert z.val('synth.delta',2)==0 and z.val('synth.duration',2)==n//2
    z.frame()
    assert z.val('synth.actual',2)==1109 and abs(z.val('synth.duration',2)-n*.75)<5
    z.frame()
    assert z.val('synth.actual',2)==1175
    z.press(' ')


def disk_tracks():
    sys.path.insert(0, 'tools')
    from add_music import add_tracks
    music = BUILD.parent/'res'/'music'
    files = [music/f for f in ('lyraii8.pt3','lyra8mix.pt3','again.etc')]
    files.extend([GRAVITY, BUILD/'mono.wav'])
    disk, names = add_tracks(wav_disk(), files)
    assert names == ['LYRAII-2.PT3','LYRA8M-2.TS','AGAIN-2.ETC','GRAVITY-.RTT','MONO-2.WAV']
    original = [b'LYRAII8 PT3',b'LYRA8MIXTS ',b'AGAIN   ETC',b'GRAVITY RTT',b'MONO    WAV']
    for i, device in enumerate([Root.AY,Root.AY,Root.SAA,Root.ULA,Root.DAC]):
        z = Spectrum(1 if i==0 else 2)
        z.mount(disk)
        z.mem[z.labels['disk_mode']] = 1
        # Damage the first track in isolation. Bad input must not reach playback.
        p = disk.index(original[i],0,2048)
        start = (disk[p+15]*16+disk[p+14])*256
        z.disk[start:start+220] = bytes(220)
        z.choose(device)
        z.choose(Menu.MUSIC)
        assert not z.val('playlist.valid') and 'Invalid file' in z.screen()
        z.press('O')
        assert z.val('playlist.valid') and names[i] in z.screen()
        part = files[i].read_bytes()[:16384]
        assert bytes(z.mem[0xc000:0xc000+len(part)]) == part
        z.press(' ')
        assert z.val('core.state') == 1


def track_names():
    from add_music import add_tracks
    music = BUILD.parent/'res'/'music'
    # Long names, spaces, repeated imports and collisions with README.TXT
    # as seen by TR-DOS CAT (eight characters plus one type byte).
    tracks = []
    for name,source in [('My tune.RTT',GRAVITY.name),('ReadMe.pt3','lyra8mix.pt3'),
                        ('Test.mix.saa','again.etc'),('Pleasure_to_paso.mod','paso.mod')]:
        path = BUILD/name
        path.write_bytes((music/source).read_bytes())
        tracks.append(path)
    disk, names = add_tracks((BUILD/'main.trd').read_bytes(), tracks+tracks[-1:]*2)
    assert names == ['MY TUNE.RTT','README-2.TS','TEST_MIX.ETC','PLEASURE.MOD',
                     'PLEASU-2.MOD','PLEASU-3.MOD']
    for entry in (b'MY TUNE RTT',b'README-2TS ',b'TEST_MIXETC',b'PLEASUREMOD',
                  b'PLEASU-2MOD',b'PLEASU-3MOD'):
        assert entry in disk[:2048]

    # A WAV probe must leave the entire catalog in place. Old prefixes
    # and near-miss extensions must not select a decoder.
    disk = wav_disk()
    mono = disk.index(b'MONO    WAV',0,2048)
    disk[mono:mono+11] = b'MD1     wAv'
    for i,entry in enumerate((b'MD1     C  ',b'MORE    MOX',b'CLIP    WA2',b'NEXT    WAV')):
        slot = 2048-16*(4-i)
        disk[slot:slot+16] = disk[mono:mono+16]
        disk[slot:slot+11] = entry
    z = Spectrum()
    z.mount(disk)
    z.mem[z.labels['disk_mode']] = 1
    z.dac_menu(0)
    z.choose(Menu.MUSIC)
    assert z.val('playlist.count') == 2 and 'MD1.wAv' in z.screen()
    z.press('P')
    assert 'NEXT.WAV' in z.screen() and z.val('playlist.valid')
    z.press(' ')


def pcm_banks():
    class FailedRead(Spectrum):
        def write_port(self, r, port, value, offset):
            super().write_port(r, port, value, offset)
            if port & 255 == 0x37 and self.val('playlist.bank') == 1:
                self.mem[0x5d0f] = 4

    z = FailedRead()
    z.mount(wav_disk())
    z.mem[z.labels['disk_mode']] = 1
    z.choose(Root.DAC)
    sp, err = z.r[12], z.mem[0x5c3d:0x5c3f]
    z.choose(Menu.MUSIC)
    assert 'Invalid file' in z.screen() and not z.val('playlist.valid')
    assert z.mem[0x5b5c] == 16 and z.val('playlist.bank') == 0
    assert z.r[12] == sp and z.r[27] == 2 and z.mem[0x5c3d:0x5c3f] == err
    assert [v for _,p,v in z.out if p==0x7ffd][-2:] == [20,16]
    z.press(" ")
    assert z.val('core.state') == 1

    z = Spectrum()
    z.mount(wav_disk())
    z.mem[z.labels['disk_mode']] = 1
    z.dac_menu(6)
    z.choose(Menu.GENERATOR)
    for _ in range(5):
        z.press("A")
    z.press("P")  # Generator only has B enabled.
    z.press("A")
    z.press("P")
    z.press(" ")
    z.choose(Menu.MUSIC)
    assert 'ABCD' in z.screen() and z.val('dac.scan') == 1
    assert z.val('dac.channels') == 1
    z.out.clear()
    z.frame('K')
    assert [port for _,port,_ in z.out] == [0xff0f,0xff1f,0xff4f,0xff5f]
    z.frame('KM')  # Both keys share a column. The full matrix sees M.
    assert z.val('core.state') == 1 and z.val('playlist.bank') == 0
    z.frame()
    z.disk[z.disk.index(b'MONO    WAV',0,2048)] = 1
    z.choose(Menu.MUSIC)
    assert 'No matching files' in z.screen() and ' Hz' not in z.screen()

    # A WAV from an external disk may not have passed through the importer.
    for hz in (11025,4000,8000):
        z = Spectrum()
        z.mount(wav_disk())
        z.mem[z.labels['disk_mode']] = 1
        i = z.disk.index(b'MONO    WAV',0,2048)
        start = (z.disk[i+15]*16+z.disk[i+14])*256
        z.disk[start+24:start+32] = hz.to_bytes(4, 'little')*2
        z.choose(Root.DAC)
        z.choose(Menu.MUSIC)
        if hz==11025:
            assert 'Invalid file' in z.screen()
            assert not z.val('playlist.valid')
            continue
        assert z.val('playlist.valid')
        assert z.val('pcm.delay') == 0x3e
        assert z.mem[z.labels['pcm.delay']+1] == (44 if hz==4000 else 16)
        z.until('pcm.advance',5000000)
        z.until('pcm.poll')
        assert z.val('playlist.bank')==1
        z.press(' ')
        assert z.val('playlist.bank') == 0 and z.mem[0x5b5c] == 16
        assert z.out[-1][2]==128
        assert z.val('core.state')==1


def open_sweep(z, device, tape=False):
    z.choose(device)
    if tape:
        z.option()
    z.choose(Menu.GENERATOR)
    for _ in range(z.val("fields.count")-1):
        z.press("A")
    assert "SETUP >" in z.screen()
    z.press("!")
    assert "Spacing" in z.screen()
    assert 'Ports' not in z.screen() and 'Device' not in z.screen()


def sweep_controls():
    sys.path.insert(0, 'tools')
    from response import schedule
    # Exercise all editable values with the keyboard first.
    z = Spectrum()
    open_sweep(z, Root.AY)
    for k in 'OOPAA':
        z.press(k)
    assert z.val('sweep.from', 2) == 30
    z.press('P')
    assert 'Step Hz ' in z.screen() and 'points' not in z.screen()
    for k in 'APAO':
        z.press(k)
    assert z.val('sweep.increment', 2) == 101 and z.val('sweep.dwell', 2) == 49
    z.press('!')
    for _ in range(47):
        z.frame()
    assert z.val('sweep.nominal', 2) == 30
    z.frame()
    assert z.val('sweep.nominal', 2) == 131
    z.press(' ')
    z.press(' ')
    z.press(' ')
    open_sweep(z, Root.SAA)
    assert z.val('sweep.from', 2) == 31 and z.val('sweep.to', 2) == 6300
    z.press(' ')
    z.press(' ')
    z.press(' ')
    open_sweep(z, Root.AY)
    assert z.val('sweep.from', 2) == 30 and z.val('sweep.to', 2) == 16000
    # Even non-periodic shapes keep gain and bias when Sweep uses sine.
    z = Spectrum()
    z.dac_menu(7)
    z.choose(Menu.GENERATOR)
    for field, val in [('waves.shape',5), ('waves.amplitude',0), ('waves.offset',160),
                       ('dac.channels',14), ('dac.scan',1)]:
        z.mem[z.labels[field]] = val
    for _ in range(8):
        z.press('A')
    z.press('!')
    z.press('!')
    z.out.clear()
    z.frame()
    assert {v for _,_,v in z.out} == {160}
    assert {p for _,p,_ in z.out} == {0xfff1,0xfff3,0xfff9,0xfffb}
    z.press(' ')
    assert z.val('waves.shape') == 5 and z.val('dac.scan') == 1
    assert z.val('outputs.profile') == 7 and z.val('dac.channels') == 14
    for device, name, lo, hi in [(Root.AY,'ay',28,16000),(Root.ULA,'ula',1,5000),
                                 (Root.DAC,'dac',1,5000),(Root.SAA,'saa',31,7800)]:
        for n, spacing, step, start, end in [(0,'standard',2,hi,lo),
                (1,'linear',837,hi,lo),(2,'log',99,hi,lo),(2,'log',8,lo,hi),
                (2,'log',1,145,120),(1,'linear',1,hi,hi)]:
            z = Spectrum()
            open_sweep(z, device)
            for field, value in [('from',start), ('to',end), ('spacing',n), ('dwell',2),
                                 (['skip','increment','percent'][n],step)]:
                z.place(z.labels['sweep.'+field], value.to_bytes(2,'little'))
            z.press('!')
            freqs = []
            while not z.val('core.finished') and len(freqs) < 400:
                freqs.append(z.val('sweep.nominal',2))
                z.frame()
                z.out.clear()
            assert z.val('core.finished')
            assert list(dict.fromkeys(freqs)) == list(schedule(name,start,end,spacing,step))


def response():
    import wave
    sys.path.insert(0, 'tools')
    import numpy as np
    from response import CENTRES, measure, export, schedule

    for device, total, tape in [(Root.AY,28,False),(Root.ULA,23,False),(Root.ULA,23,True),
                                (Root.DAC,23,False),(Root.SAA,24,False)]:
        z = Spectrum()
        open_sweep(z, device, tape)
        z.out.clear()
        z.press('!')
        if device == Root.ULA:
            assert {v for _,p,v in z.out if p & 255 == 254} == {7, 15 if tape else 23}
        z.press('!')
        assert z.val('sweep.hold')
        z.press('P')
        assert z.val('sweep.nominal',2) == 40
        z.press('O')
        z.press('!')
        seen = []
        regs = {}
        while not z.val('core.finished') and len(seen) <= 1500:
            f = z.val('sweep.actual',2)
            seen.append(z.val('sweep.nominal',2))
            if device == Root.AY:
                period = z.psg[0][0]+256*z.psg[0][1]
                assert abs(1773450/(16*period)-f) <= .51
            elif device == Root.SAA:
                regs.update((a[2],b[2]) for a,b in zip(z.out, z.out[1:])
                            if a[1] == 511)
                assert abs(15625*2**(regs[16]&7)/(511-regs[8])-f) <= .51
            z.out.clear()
            z.frame()
        assert list(dict.fromkeys(seen)) == list(CENTRES[:total])
        assert z.val('core.finished') and not z.val('synth.running')
        silent(z)
        assert z.screen().splitlines()[-2].strip().endswith('Back')
        assert not z.screen().splitlines()[-1].strip()
        z.press('!')
        assert 'RUNNING' in z.screen() and z.val('sweep.nominal',2) == 31
        z.press(' ')
        assert not z.val('core.parent',2) and 'SETUP >' in z.screen()
        assert z.val('fields.index') == z.val('fields.count') - 1
        assert z.val('core.state') == 2 and not z.val('synth.running')
        z.press(' ')
        assert z.val('core.state') == 1
    # End-to-end test of the external analyzer. Known -6.02 dB shelf,
    # stereo gain difference, a third harmonic and an unknown recording offset.
    rate = 24000
    t = np.arange(round(rate*1.025))/rate
    pieces = [np.zeros(rate//2)]
    for hz in CENTRES[:23]:
        pieces.append((.4 if hz<=1000 else .2)*np.sin(2*np.pi*hz*t)+.06*np.sin(6*np.pi*hz*t))
    x = np.concatenate(pieces)
    path = BUILD/'response.wav'
    with wave.open(str(path), 'wb') as stream:
        stream.setparams((2,2,rate,0,'NONE',''))
        stream.writeframes((np.column_stack((x, x*.5))*32767).astype('<i2').tobytes())
    result = measure(path,'dac')
    for f, measured, levels, relative, clip in result:
        assert abs(f-measured)<.2 and abs(levels[0]-levels[1]-6.02)<.05
        assert np.allclose(relative, 0 if f<=1000 else -6.02, atol=.1)
        assert not any(clip)
    export(path, result)
    assert path.with_suffix('.svg').is_file()

    # Distinguish neighbouring steps by their peak frequency. A simple
    # +/-10 percent match can lock one or more points early or late.
    rate2 = 12000
    for spacing, stride, first, last in [('linear',10,1000,2000),
                                         ('linear',100,1000,2000), ('log',1,2000,1100)]:
        hz = schedule('dac',first,last,spacing,stride)
        levels = np.where(np.arange(len(hz))%2, .5, .25)
        t = np.arange(round(rate2*.504))/rate2
        y = (np.sin(2*np.pi*hz[:,None]*t)*levels[:,None]).ravel()
        y = np.concatenate((np.zeros(rate2//10), y))
        synthetic = BUILD/'linear.wav'
        with wave.open(str(synthetic),'wb') as stream:
            stream.setparams((1,2,rate2,0,'NONE',''))
            stream.writeframes((y*32767).astype('<i2').tobytes())
        result = measure(synthetic,'dac',frames=25,from_hz=first,to_hz=last,
                         spacing=spacing,step=stride)
        assert np.allclose([r[2][0] for r in result], 20*np.log10(levels), atol=.3)
        assert np.allclose([r[1] for r in result], hz, atol=.3)

    # Build a WAV from emulated OUT timestamps, holding each DAC code
    # until the next sample. Recover all points, including the expected
    # high-frequency attenuation of a zero-order hold.
    z = Spectrum()
    open_sweep(z, Root.DAC)
    z.out.clear()
    z.press('!')
    finish(z)
    ports = np.array([(t,v) for t,p,v in z.out if p==0xfffb])
    times = (ports[:,0]-ports[0,0])/3546900
    idx = np.searchsorted(times, np.arange(0,times[-1],1/rate), side='right')-1
    data = (ports[idx,1]-128)*256
    path = BUILD/'z80-dac.wav'
    with wave.open(str(path),'wb') as stream:
        stream.setparams((1,2,rate,0,'NONE',''))
        stream.writeframes(data.astype('<i2').tobytes())
    result = measure(path,'dac')
    for f,measured,levels,relative,clip in result:
        expected = 20*np.log10(np.sinc(f/14188)/np.sinc(1000/14188))
        hz = round(f*65536/14188) * (3546900/250)/65536
        assert abs(hz-measured)<.1 and abs(relative[0]-expected)<.08
    export(path,result)


def response_validation():
    import wave
    sys.path.insert(0, 'tools')
    import numpy as np
    from response import measure, generated_hz, schedule
    rate = 24000
    path = BUILD/'validate.wav'

    def record(hz, start=0, device='dac', first=1000, last=1100, step=10, frames=25):
        t = np.arange(rate*frames//50)/rate
        data = np.sin(2*np.pi*np.array(hz)[:,None]*t).ravel()
        if start:
            data = np.concatenate((np.zeros(start),data[:-start]))
        with wave.open(str(path),'wb') as stream:
            stream.setparams((1,2,rate,0,'NONE',''))
            stream.writeframes((data*8192).astype('<i2').tobytes())
        return measure(path,device,frames=frames,from_hz=first,to_hz=last,spacing='linear',step=step)

    tones = np.arange(1000,1101,10)
    for bad, start in [(np.full(11,1050),0), (np.where(tones == 1050, 0, tones),0),
                       (np.where(tones == 1050, 1040, tones),0), (tones,rate)]:
        try:
            record(bad,start)
        except ValueError:
            continue
        raise AssertionError('Accepted a held, missing or truncated step')

    # At high frequencies a one-hertz omission fits inside the absolute
    # tolerance. Check transitions in both directions, including DDS rounding.
    for first, last, frames in [(4500,4510,10), (4980,4990,25), (4990,4980,25)]:
        settings = dict(first=first, last=last, step=1, frames=frames)
        narrow = schedule('dac',first,last,'linear',1)
        if frames == 25:
            narrow = np.rint(narrow*65536/14188) * (3546900/250)/65536
        assert len(record(narrow, **settings)) == len(narrow)
        narrow[5] = narrow[4]
        try:
            record(narrow, **settings)
        except ValueError:
            continue
        raise AssertionError('Accepted a repeated step in a narrow sweep')

    # A clock error affects the entire sweep. Quantized PSG sweeps can
    # legitimately assign several consecutive points the same period.
    assert len(record(tones*1.015)) == len(tones)
    for device in ('ay','saa'):
        values = generated_hz(device, schedule(device,5000,5600,'linear',10))
        assert np.any(np.diff(values) == 0)
        rows = record(values,device=device,first=5000,last=5600)
        assert np.allclose([r[1] for r in rows],values,atol=.2)


def cadence(trace, cycles=250):
    assert len(trace) >= 250
    assert {b[0]-a[0] for a,b in zip(trace,trace[1:])} == {cycles}


def menu_ports():
    # The same read-only row belongs to every device menu, in both palettes.
    cases = [
        (Root.AY, 'PSG',       ['#FFFD #BFFD']*3),
        (Root.ULA, 'Frequency', ['#FE.4', '#FE.3']),
        (Root.DAC, 'Waveform',  ['FB','DD','B3 (cmd BB)','DF','0F 4F','FB 4F',
                                   '0F 1F 4F 5F','F1 F3 F9 FB']),
        (Root.SAA, 'Channel',   ['#01FF #00FF','#FFFD #BFFD']),
    ]
    for night, text, value in [(False,0x38,0x39), (True,7,6)]:
        for device, first, ports in cases:
            z = Spectrum()
            if night:
                z.choose(Root.THEME)
            z.out.clear()
            z.choose(device)
            assert all(p == 0x7ffd for _,p,_ in z.out)
            for port in ports:
                expected = ('  Ports           '+port).ljust(32)
                assert z.screen().splitlines()[3] == expected
                assert z.mem[0x5800+3*32+2] == text
                assert z.mem[0x5800+3*32+18] == value
                z.choose(Menu.GENERATOR)
                panel = z.screen()
                assert not any(word in panel for word in ('Ports','Device','#FE.','#FFFD','#01FF'))
                assert panel.splitlines()[5][2:].startswith(first) and z.val('fields.index') == 0
                z.press(' ')
                assert z.screen().splitlines()[3] == expected
                z.out.clear()
                z.option()
                assert not z.out
            assert z.screen().splitlines()[3].strip() == 'Ports           '+ports[0]


def device_selection():
    z = Spectrum()
    assert z.screen().count('Beeper / Tape Out') == 1
    assert z.val('core.split') == Root.THEME
    z.choose(Root.ULA)
    assert 'Device          Beeper' in z.screen()
    z.out.clear()
    z.option()
    z.option(1)
    assert 'Device          Tape Out' in z.screen() and 'Repeat          ON' in z.screen()
    z.press(' ')
    z.choose(Root.DAC)
    assert 'Device          Pentagon/ATM' in z.screen()
    z.option()
    assert 'Device          Scorpion' in z.screen()
    z.choose(Menu.GENERATOR)
    assert 'Device' not in z.screen() and 'Ports' not in z.screen()
    assert 'Waveform        SINE' in z.screen()
    z.press('P')
    assert 'Waveform        SQUARE' in z.screen()
    z.press(' ')
    assert 'Device          Scorpion' in z.screen() and 'Ports           DD' in z.screen()
    z.press(' ')
    z.choose(Root.ULA)
    assert 'Device          Tape Out' in z.screen()
    z.option()
    assert 'Device          Beeper  ' in z.screen() and 'Repeat          ON' in z.screen()
    assert not any(v & 24 for _,p,v in z.out if p & 255 == 254)
    z.choose(Menu.GENERATOR)
    z.out.clear()
    z.press('!')
    assert {v for _,p,v in z.out if p == 0xfffe} == {7, 23}
    z.press(' ')


def ula():
    for name, bit, pin in [('Beeper',16,'#FE.4'), ('Tape Out',8,'#FE.3')]:
        for night in (0,1):
            z = Spectrum()
            if night:
                z.choose(Root.THEME)
            border = 0 if night else 7
            z.choose(Root.ULA)
            if bit == 8:
                z.option()
            assert 'Device          '+name in z.screen() and 'Ports           '+pin in z.screen()
            z.choose(Menu.GENERATOR)
            assert name not in z.screen() and pin not in z.screen()
            assert 'Frequency  Hz' in z.screen()
            z.out.clear()
            z.press('!')
            cadence(z.out)
            assert {v for _,p,v in z.out if p == 0xfffe} == {border, border|bit}
            z.press(' ')
            assert z.out[-1][2] == border
            for kind in (Menu.SOUND,Menu.MUSIC):
                z.out.clear()
                z.choose(kind)
                assert name in z.screen() and pin not in z.screen()
                assert {v for _,p,v in z.out if p & 255 == 254} == {border, border|bit}
                if kind == 1:
                    assert finish(z,30) == 16
                else:
                    assert 'GravityFallsArepeggios' in z.screen()
                    assert z.val('synth.actual',2) == 349
                    assert finish(z,220) == 211
                assert z.out[-1][2] == border
                z.press(' ')


def dac():
    profiles = [[251],[221],[179],[223],[15,79],[251,79],[15,31,79,95],[241,243,249,251]]
    for idx, ports in enumerate(profiles):
        z = Spectrum()
        z.out.clear()
        z.dac_menu(idx)
        expected = 'B3 (cmd BB)' if idx == 2 else ' '.join(f'{port:02X}' for port in ports)
        assert z.screen().splitlines()[3].strip() == 'Ports           '+expected
        assert z.mem[0x5800+3*32+18] == 0x39
        z.choose(Menu.GENERATOR)
        assert not z.out
        assert 'Ports' not in z.screen() and 'Device' not in z.screen()
        for _ in range(5):
            z.press('A')
        z.press('O')
        z.press('!')
        expected_ports = {0xff00+p for p in ports}
        if idx == 2:
            expected_ports.add(0xffbb)
            assert z.out[0][1:] == (0xffbb,14)
        assert {p for _,p,_ in z.out} == expected_ports
        traces = [[e for e in z.out if e[1] & 255 == p][1:] for p in ports]
        for tr in traces:
            cadence(tr)
            assert [v for _,_,v in tr] == [v for _,_,v in traces[0]]
        z.press(' ')
        end = [(0xff00+p,128) for p in ports]
        if idx == 2:
            end.append((0xffbb,0))
        assert [(p,v) for _,p,v in z.out[-len(end):]] == end
    z = Spectrum()
    z.choose(Root.THEME)
    z.dac_menu(7)
    z.choose(Menu.GENERATOR)
    for _ in range(5):
        z.press('A')
    for _ in range(4):
        z.press('P')
    z.press('A')
    z.press('P')
    z.press('!')
    for mask in [1,4,1,4]:
        assert z.val('dac.current') == mask
        z.frame()
    z.press(' ')
    # Returning from the generator must restore the header. Wrapping to mono
    # clears the other three addresses without writing to any DAC.
    assert 'Ports           F1 F3 F9 FB' in z.screen()
    assert z.mem[0x5800+3*32+18] == 0x06
    z.out.clear()
    z.option()
    assert z.screen().splitlines()[3].strip() == 'Ports           FB'
    assert 'Device          Pentagon/ATM' in z.screen()
    z.choose(Menu.GENERATOR)
    assert not z.out and z.val('dac.channels') == 0
    z.press('!')
    assert {p for _,p,_ in z.out} == {0xfffb}
    z.press(' ')
    for wave in range(7):
        z = Spectrum()
        z.choose(Root.DAC)
        z.choose(Menu.GENERATOR)
        for _ in range(wave):
            z.press('P')
        z.out.clear()
        z.press('!')
        cadence(z.out[1:])
        v = [v for _,_,v in z.out[1:]]
        if wave in (2,3):
            # Triangle and saw are generated from the scaled LUT before play.
            table, scale = z.labels['synth.wave'], z.labels['synth.levels']
            for i in range(256):
                src = i if wave == 3 else 2*min(i,255-i)
                assert z.mem[table+i] == z.mem[scale+src]
        if wave == 0:
            assert min(v) == 64 and max(v) == 192 and len(set(v)) > 90
        elif wave == 1:
            assert set(v) == {64,192}
        elif wave == 2:
            assert max(abs(a-b) for a,b in zip(v,v[1:])) <= 19
        elif wave == 3:
            assert any(a-b > 100 for a,b in zip(v,v[1:]))
        elif wave == 4:
            assert len(set(v)) > 90
        elif wave == 5:
            assert set(v) == {128}
        else:
            assert set(v) == {1<<b for b in range(8)}
        z.press('!')
        assert z.out[-1][2] == 128


if __name__ == '__main__':
    for suite in (boot, disk_help, navigation, registers, families, bus_phases, bus, bus_colours, manual,
                  probe_faults, mixer_guard, selector_scope, repeat_unavailable, signatures, extended_probe,
                  saa_editor, dac_editor, ula_editor, listening, music, pt3_contexts, saa, saa_meters, etracker_groups,
                  midi_uart, midi_parallel, midi_scenarios, midi_pan_stop, midi_manual,
                  midi_shutdown_errors,
                  midi_piano, midi_songs, midi_events_test, midi_bad_files,
                  playlists, disk_tracks, track_names, pcm_banks, standalone_mod, multichannel_wav, mod_music, mod_files,
                  sweep_controls, response, response_validation, rtttl_pitch, rtttl_songs, rtttl_files,
                  menu_ports, device_selection, ula,
                  dac, dac_sound, keyboards, gs_covox, hardware_gs, gs_link, gs_ram, gs_synth, chip_probes, chip_tones,
                  chip_editors, chip_songs, chip_timing, chip_failures, conversion, themes, timing, live_edit, contention):
        suite()
        print('PASS', suite.__name__)
