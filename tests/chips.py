"""Decode I/O on the hardware side of the three synth interfaces."""
from pathlib import Path
import gzip
import struct
import sys
from machine import Menu, BUILD, Root, Spectrum
from skoolkit.ccmiosimulator import CCMIOSimulator

sys.path.insert(0, str(Path("tools").resolve()))
from add_music import add_tracks
from register_music import validate, psid, vgm, legal


DEVICES = Root.TSFM, Root.SID, Root.OPL3
INTERFACES = [(Root.TSFM,False),(Root.SID,False),(Root.SID,True),(Root.OPL3,False)]
TRACKS = 'prism.vgy', 'orbit.sir', 'relay.vg3'
CLOCKS = [(69888,3500000), (70908,3546900), (71680,3584000), (141816,7000000),
          (283632,14000000), (567264,28000000)]


class Hardware(Spectrum):
    def __init__(self, device, ay=False, alias=False, clock=1, **kw):
        self.target, self.ay, self.alias = device, ay, alias
        self.registers = [bytearray(256) for _ in range(2)]
        self.selected = None
        self.status = [0,0]
        self.busy = [0,0]
        self.deadline = [[None,None] for _ in range(2)]
        self.last_opl = -10000
        self.gates = [0]*6
        self.events = []
        self.speed = CLOCKS[clock][1]
        super().__init__(period=CLOCKS[clock][0], **kw)
        self.choose(device)
        if ay:
            self.option()
        assert not self.events

    def write_port(self, r, port, value, offset):
        super().write_port(r, port, value, offset)
        t = r[25]+offset
        if port == 0xfffd:
            if value >= 0xf0:
                self.selected = value
            else:
                self.address = value
            return
        if port == 0xbffd:
            if self.target == Root.SID:
                assert self.ay and self.selected == 0xfc
                bank = 0
            else:
                assert self.selected in range(0xf8,0xfc)
                bank = self.ym()
                assert t >= self.busy[bank]
                self.busy[bank] = t+int(192*self.speed/3500000)
            reg = self.address
        elif port & 255 == 0xcf:
            assert self.target == Root.SID and not self.ay
            bank, reg = 0, port >> 8
        elif 0xc4 <= port & 255 <= 0xc7:
            assert self.target == Root.OPL3 and port >> 8 == 255
            if not port & 1:
                self.address = value
                assert (t-self.last_opl)*1000000 >= self.speed*0.28
                self.latch = port
                self.last_opl = t
                return
            assert port == self.latch+1
            assert (t-self.last_opl)*1000000 >= self.speed*0.28
            self.last_opl = t
            bank, reg = (port-0xffc5)//2, self.address
        else:
            return

        self.events.append((t,bank,reg,value))
        self.registers[bank][reg] = value
        if self.target == Root.TSFM:
            assert reg >= 0x24
            if reg == 0x27:
                self.status[bank] &= ~(value >> 4)
                regs = self.registers[bank]
                clocks = ((1024 - 4*regs[36] - (regs[37]&3))*72, (256-regs[38])*1152)
                for i in range(2):
                    enabled = value & (value >> 2) & (1 << i)
                    self.deadline[bank][i] = t+clocks[i]*self.speed/3500000 if enabled else None
            if reg == 0x28 and value & 3 < 3:
                self.gates[bank*3+(value & 3)] = value >> 4
        if self.target == Root.OPL3 and not bank and reg == 4:
            if value & 128:
                self.status[0] = 0
            else:
                for i, us in enumerate((80,320)):
                    cycles = (256-self.registers[0][i+2])*us*self.speed/1000000
                    self.deadline[0][i] = t+cycles if value & (1 << i) else None

    def ym(self):
        return 0 if self.alias else 1-(self.selected & 1)

    def read_port(self, r, port):
        if port == 0xfffd and self.target == Root.TSFM:
            assert self.selected in (0xf9,0xf8)
            b = self.ym()
            for i, deadline in enumerate(self.deadline[b]):
                if deadline and r[25] >= deadline:
                    self.status[b] |= 1 << i
            return self.status[b] | 128*(r[25] < self.busy[b])
        if port == 0xffc4 and self.target == Root.OPL3:
            for i, deadline in enumerate(self.deadline[0]):
                if deadline and r[25] >= deadline:
                    self.status[0] |= 0x80 | (0x40 >> i)
            return self.status[0]
        if self.target == Root.SID and (port == 0xfffd or port & 255 == 0xcf):
            reg = self.address if self.ay else port >> 8
            assert not self.ay or self.selected == 0xfc
            gate = self.registers[0][18]
            if reg == 27 and not gate & 8:
                return r[25] >> 7 & 255
            if reg == 28 and gate & 1:
                return 255
            return 0
        return super().read_port(r, port)

    def silent(self):
        if self.target == Root.TSFM:
            assert not any(self.gates) and self.selected == 0xff and not any(self.status)
        if self.target == Root.SID:
            assert not self.registers[0][24] and not any(self.registers[0][4:19:7])
            assert not self.ay or self.selected == 0xff
        if self.target == Root.OPL3:
            assert not any(v&32 for bank in self.registers for v in bank[176:185])
            assert not self.registers[0][189] and not self.registers[1][5]
            for bank in self.registers:
                for slot in (s for s in range(22) if s%8 < 6):
                    assert bank[64+slot] == 63 and bank[128+slot] == 15
            assert not self.status[0] and self.out[-1][1] & 255 == 254

    def pitch(self):
        regs = self.registers[0]
        if self.target == Root.SID:
            hz = 1000000 if self.val('sid.clock') else 985248
            return int.from_bytes(regs[0:2],'little')*hz/2**24
        if self.target == Root.TSFM:
            return ((regs[164]&7)*256+regs[160])*3500000/72*2**((regs[164]>>3)-21)
        return ((regs[176]&3)*256+regs[160])*14318180/288*2**(((regs[176]>>2)&7)-20)


def chip_probes():
    for device,ay in INTERFACES:
        z = Hardware(device,ay)
        z.choose(Menu.AUTO)
        assert 'NO READBACK' not in z.screen() and 'OK' in z.screen(), z.screen()
        z.silent()
        z.press(' ')
        z.events.clear()
        z.choose(Menu.SOUND)
        for _ in range(1200):
            if z.val('core.finished'):
                break
            if device == Root.OPL3 and z.val('chip.pos') >= 34:
                step = z.val('chip.pos') - 34
                if z.val('chip.ticks') == 30:
                    assert ['Bass drum','Snare','Tom','Cymbal','Hi-hat'][step] in z.screen()
                    assert not any(v&32 for v in z.registers[0][182:185])
            z.frame()
        assert z.val('core.finished') == 1
        z.silent()
        if device == Root.TSFM:
            assert {(b,v&3) for _,b,r,v in z.events if r==40 and v&240} == {
                (b,c) for b in range(2) for c in range(3)}
            assert {v&7 for _,b,r,v in z.events if r==176} == set(range(8))
        if device == Root.SID:
            assert {v&240 for _,_,r,v in z.events if r==4 and v&1} == {16,32,64,128}
            assert {v>>4 for _,_,r,v in z.events if r==24} == {0,1,2,4}
            assert {v for _,_,r,v in z.events if r==3} >= {2,8}
            assert any(r==4 and v==16 for _,_,r,v in z.events)
        if device == Root.OPL3:
            assert {v for _,b,r,v in z.events if b and r==4} == {0,1,2,4,8,16,32}
            assert {v for _,b,r,v in z.events if r==189} == {0,33,34,36,40,48}
            assert {v for _,_,r,v in z.events if r==224} == set(range(8))
            assert len({(b,r) for _,b,r,v in z.events if 176<=r<185 and v&32}) == 18
        z = Spectrum()
        z.choose(device)
        z.choose(Menu.AUTO)
        assert 'NO READBACK' in z.screen()
    z = Hardware(Root.TSFM,alias=True)
    z.choose(Menu.AUTO)
    assert 'Independent    NO READBACK' in z.screen()


def chip_tones():
    for device in DEVICES:
        for clock in range(6):
            z = Hardware(device,clock=clock)
            if device == Root.SID and clock%2:
                z.option(1)
            z.choose(Menu.GENERATOR)
            assert not z.events
            z.press('!')
            assert abs(z.pitch()-440) < 0.6, (device,z.pitch())
            z.press('!')
            z.silent()
            for _ in range(z.val('fields.count')-1):
                z.press('A')
            z.press('!')
            z.press('!')
            for hz in (31,60,137,440,681,1000,1490,2500,3000):
                # Apply the same frequency through the actual sweep callback.
                z.place(z.labels['sweep.nominal'], hz.to_bytes(2,'little'))
                z.place(z.labels['sweep.left'], [255])
                z.press('!')
                assert abs(z.pitch()-hz) < max(0.1,hz/900), (device,hz,z.pitch())
                assert abs(z.pitch()-z.val('sweep.actual',2)) < .65
            z.press(' ')
            z.silent()
            z.press(' ')
            z.press(' ')
            assert z.val('playlist.bank') == 0
    z = Hardware(Root.OPL3)
    z.choose(Menu.GENERATOR)
    z.press('A')
    z.press('P')
    z.press('Q')
    z.press('O')
    z.press('!')
    assert z.registers[1][4] == 32 and z.registers[1][178]&32
    z.press(' ')
    z.silent()


def chip_editors():
    for device,ay in INTERFACES:
        z = Hardware(device,ay)
        z.choose(Menu.EDITOR)
        if device == Root.OPL3:
            assert z.out[-1][1] & 255 == 0xfe and z.out[-1][2] == z.val('theme.current.border')
        seen = {(b,r) for _,b,r,v in z.events}
        expected = {(b,r) for b in range(1 if device==Root.SID else 2) for r in range(256)
                    if legal(DEVICES.index(device),b,r)}
        assert seen == expected, (device,seen^expected)
        z.press('A')
        for k in '!5A':
            z.press(k)
        assert z.events[-1][3] == 90
        if device == Root.OPL3:
            assert z.out[-1][1] & 255 == 0xfe and z.out[-1][2] == z.val('theme.current.border')
        z.press('Q')
        z.press('O')
        assert z.val('regview.bank') == int(device!=Root.SID)
        z.press('P')
        assert z.val('editor.written') == 90
        rows = set()
        for _ in range(40):
            group = z.val('regview.first')
            base = z.labels['regview.list']+group
            for r in z.mem[base:base+z.mem[z.labels['regview.layout']+1]]:
                rows.add((z.val('regview.bank'),r))
            z.press('P')
            if not (z.val('regview.first') or z.val('regview.bank')):
                break
        assert rows == expected
        z.press(' ')
        z.silent()


def decode(raw):
    pos,bank,frame = 20,0,0
    events = []
    while True:
        ticks,count = raw[pos:pos+2]
        pos += 2
        if not (ticks or count):
            assert pos == len(raw)
            return frame,events
        for _ in range(count):
            r,v = raw[pos:pos+2]
            pos += 2
            if r==255:
                bank = v
            else:
                events.append((frame,bank,r,v))
        frame += ticks


def chip_songs():
    for disk in (False,True):
        for device,ay in INTERFACES:
            z = Hardware(device,ay)
            if disk:
                z.mount((BUILD/'main.trd').read_bytes())
                z.mem[z.labels['disk_mode']] = 1
            raw = (Path('res/music')/TRACKS[DEVICES.index(device)]).read_bytes()
            length,expected = decode(raw)
            pos = z.val('core.selected')
            for _ in range(pos):
                z.press('Q')
            z.frame('!')
            z.events.clear()
            actual = []
            for i in range(length):
                start = len(z.events)
                z.frame()
                actual.extend((i,b,r,v) for _,b,r,v in z.events[start:])
                assert not z.val('core.finished')
            assert actual == expected
            z.frame()
            assert z.val('core.finished') == 1
            z.silent()
            z.press(' ')
            z.press(' ')
            assert z.val('playlist.bank') == 0
    for device in DEVICES:
        z = Hardware(device)
        raw = (Path('res/music')/TRACKS[DEVICES.index(device)]).read_bytes()
        z.mount((BUILD/'main.trd').read_bytes())
        z.mem[z.labels['disk_mode']] = 1
        slot = z.disk.index(TRACKS[DEVICES.index(device)].split('.')[0].upper().encode(),0,2048)
        start = (z.disk[slot+15]*16+z.disk[slot+14])*256
        z.disk[start+3] = 42
        z.choose(Menu.MUSIC)
        assert not z.events and z.val('core.finished') == 2
        z.disk[start+3] = raw[3]
        z.disk[start+22] = 0xfe
        z.press('!')
        assert z.val('core.finished') == 2
        z.silent()


def conversion():
    v = bytearray(256)
    v[:4] = b'Vgm '
    struct.pack_into('<I',v,8,0x171)
    struct.pack_into('<I',v,52,256-52)
    v += bytes.fromhex('55 07 FF 55 28 F1 A5 28 F0 63 55 28 01 61 E4 06 66')
    y = vgm(v,'Test')
    assert validate(y)=='VGY'
    assert decode(y)==(3,[(0,0,40,241),(0,1,40,240),(1,0,40,1)])
    assert vgm(gzip.compress(v),'Test')==y
    ym = BUILD/'ym.vgz'
    ym.write_bytes(gzip.compress(v))
    v[256:]=bytes.fromhex('5F 05 01 5E B2 32 62 70 61 92 00 5F B1 31 63 66')
    assert decode(vgm(v,'Two')) == (2,[(0,1,5,1),(0,0,178,50),(1,1,177,49)])
    opl = BUILD/'opl.vgm'
    opl.write_bytes(v)
    data = bytearray(124)
    struct.pack_into('>4s7HI', data, 0, b'PSID',2,124,0x1000,0x1000,0x1004,2,1,0)
    data.extend(bytes.fromhex('8D 18 D4 60 A9 11 8D 04 D4 60'))
    sid = psid(data,'Test',1,2)
    assert decode(sid) == (50,[(0,0,24,1)]+[(i,0,4,17) for i in range(50)])
    mos = BUILD/'mos.sid'
    mos.write_bytes(data)
    image,names = add_tracks((BUILD/'main.trd').read_bytes(),[ym,mos,opl],seconds=1,subtune=2)
    assert names == ['YM.VGY','MOS.SIR','OPL.VG3']
    # Compare Spectrum traffic with the source commands above, independently
    # of the stream decoder. The PSID init receives subtune 2 as A=1.
    for device, frames, expected in [
            (Root.TSFM,3,[(0,0,40,241),(0,1,40,240),(1,0,40,1)]),
            (Root.OPL3,2,[(0,1,5,1),(0,0,178,50),(1,1,177,49)]),
            (Root.SID,50,[(0,0,24,1)]+[(i,0,4,17) for i in range(50)])]:
        z = Hardware(device)
        z.mount(image)
        z.mem[z.labels['disk_mode']] = 1
        z.choose(Menu.MUSIC)
        z.frame('P')
        actual = []
        for i in range(frames):
            z.events.clear()
            z.frame()
            actual.extend((i,b,r,w) for _,b,r,w in z.events)
        assert actual == expected
        z.frame()
        assert z.val('core.finished') == 1
        z.silent()
        z.press('O')
        assert z.val('playlist.valid') and not z.val('core.finished')
        z.press(' ')
        z.silent()

    # An OPL setup followed by a rest still writes even ULA ports.
    opl.write_bytes(v[:256]+bytes.fromhex('5F 05 01 5E B2 12 63 63 66'))
    image,_ = add_tracks((BUILD/'main.trd').read_bytes(),[opl])
    z = Hardware(Root.OPL3)
    z.mount(image)
    z.mem[z.labels['disk_mode']] = 1
    z.choose(Menu.MUSIC)
    z.frame('P')
    z.out.clear()
    z.frame()
    assert z.out[-1][1] & 255 == 0xfe and z.out[-1][2] == z.val('theme.current.border')
    z.press(' ')
    z.silent()

    opl.write_bytes(v[:256]+bytes.fromhex(
        '5E B6 20 63 5E BD 30 63 5E BD 25 63 5E BD 00 63 66'))
    image,_ = add_tracks((BUILD/'main.trd').read_bytes(),[opl])
    z = Hardware(Root.OPL3)
    z.mount(image)
    z.mem[z.labels['disk_mode']] = 1
    z.choose(Menu.MUSIC)
    z.frame('P')
    for mask in (1,1,6,1):
        z.frame()
        row = 0x5800+14*32+22
        lit = sum(1<<i for i in range(3) if z.mem[row+2*i] != z.val('theme.current.text'))
        assert lit == mask
    z.press(' ')
    z.silent()

    # 512 initialization pairs may cross two 255-pair records.
    full = v[:256]+bytes.fromhex('55 40 77')*512+bytes.fromhex('63 66')
    assert decode(vgm(full,'Init')) == (1,[(0,0,64,119)]*512)
    # Even the first 50 Hz frame has a budget after a wait or key-on.
    burst = bytes.fromhex('55 40 77')*36+bytes.fromhex('63 66')
    for invalid in [v[:256]+bytes.fromhex('55 28 F0 70')+burst,
                    v[:256]+bytes.fromhex('55 28 F0')+burst,
                    v[:256]+bytes.fromhex('70 55 40 77')+burst,
                    full[:-2]+bytes.fromhex('55 40 77 63 66'),v[:-1],
                    v[:256]+bytes([0x51]),v[:256]+bytes.fromhex('55 28 F0 5E A0 11 66'),
                    v[:256]+b'\x63'+bytes.fromhex('55 28 F1')*50+b'\x66']:
        try:
            vgm(invalid,'invalid')
            raise AssertionError('bad VGM accepted')
        except ValueError:
            pass
    for invalid in (data[:120],b'RSID'+data[4:],data[:21]+b'\x01'+data[22:]):
        try:
            psid(invalid,'bad')
            raise AssertionError('bad PSID accepted')
        except ValueError:
            pass
    # Put the next event across the page boundary, in a full 32 KiB file.
    raw = y[:20]+bytes([1,18])+bytes([0x30,1])*18
    raw += (bytes([1,17])+bytes([0x30,1])*17)*908
    raw += bytes([1,9])+bytes([0x30,3])*9+bytes(2)
    assert len(raw) == 32768
    path = BUILD/'long.vgy'
    path.write_bytes(raw)
    image,names = add_tracks((BUILD/'main.trd').read_bytes(),[path])
    assert names == ['LONG.VGY']
    z=Hardware(Root.TSFM)
    z.mount(image)
    z.mem[z.labels['disk_mode']] = 1
    z.choose(Menu.MUSIC)
    z.frame('P')
    z.events.clear()
    for _ in range(910):
        z.frame()
    assert [(b,r,v) for t,b,r,v in z.events] == [e[1:] for e in decode(raw)[1]]
    z.frame()
    assert z.val('core.finished') == 1
    z.silent()


def chip_timing():
    # Key transitions exercise the longest write path. Frame 100 redraws
    # seconds and crosses a cache line. Test with 128K memory contention.
    for device, reg, on in zip(DEVICES, (40,4,0xb0), (240,17,32)):
        track = TRACKS[DEVICES.index(device)]
        data = (Path('res/music')/track).read_bytes()[:20]
        data += (bytes([1,36])+bytes([reg,0,reg,on])*18)*120 + bytes(2)
        path = BUILD/('dense.'+track[-3:])
        path.write_bytes(data)
        image,_ = add_tracks((BUILD/'main.trd').read_bytes(),[path])
        for clock,(period,_) in enumerate(CLOCKS):
            z = Hardware(device,clock=clock,simulator=CCMIOSimulator)
            z.mount(image)
            z.mem[z.labels['disk_mode']] = 1
            z.choose(Menu.MUSIC)
            z.frame('P')
            z.events.clear()
            for i in range(120):
                z.frame()
            assert len(z.events) == 120*36
            start = z.events[0][0]//period
            assert all(t//period-start == i//36 for i,(t,b,r,v) in enumerate(z.events))
            z.press(' ')
            z.silent()


def chip_failures():
    class Latched(Hardware):
        def read_port(self, r, port):
            if port in (0xfffd,0xffc4) or port & 255 == 0xcf:
                return 0xe3
            return super().read_port(r,port)

    for device,ay in INTERFACES:
        z = Latched(device,ay)
        z.choose(Menu.AUTO)
        assert 'OK' not in z.screen() and 'NO READBACK' in z.screen()
        z.press(' ')
        z.choose(Menu.GENERATOR)
        z.press('!')
        assert abs(z.pitch()-440) < 0.6
        z.press(' ')
        z.silent()
        z.option(2 if device==Root.SID else 0)
        z.choose(Menu.MUSIC)
        for _ in range(550):
            z.frame()
            if z.val('core.again'):
                break
        assert z.val('core.again') and not z.val('core.finished')
        z.press(' ')
        z.silent()
