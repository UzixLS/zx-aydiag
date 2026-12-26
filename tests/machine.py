"""Run the actual AYDiag binary with a deterministic 128K bus."""
from pathlib import Path
import re
import sys

sys.path.insert(0, '.deps')
from skoolkit.csimulator import CSimulator
from skoolkit.pagingtracer import SliceableMemory

BUILD = Path('build')
KEYS = {k: (1 << row, 1 << bit)
        for row, keys in enumerate(('^ZXCV','ASDFG','QWERT','12345','09876',
                                    'POIUY','!LKJH',' _MNB'))
        for bit, k in enumerate(keys)}
MASKS = [255, 15, 255, 15, 255, 15, 31, 255, 31, 31, 31, 255, 255, 15, 255, 255]


class Root:
    AY, ULA, DAC, SAA, MIDI, TSFM, GS, SID, OPL3, THEME, EXIT = range(11)


class Menu:
    MUSIC, SOUND, PIANO, GENERATOR, EDITOR = range(5)
    AUTO, REGISTERS, ADDRESS, TURBOSOUND, COMPARE, BUS, CONFIG = range(5,12)
    MIDI_CHANNEL, MIDI_MANUAL = 3, 4
    GS_AUTO, GS_BUS, GS_RAM, GS_CONFIG = 4, 5, 6, 7


class Spectrum:
    def __init__(self, chips=2, fault=None, binary='main', load=True, period=70908,
                 simulator=CSimulator, tsfm_pro=False):
        self.labels = {k: int(v, 16) for k, v in re.findall(
            r'^([\w.]+): EQU 0x([\da-fA-F]+)', (BUILD / (binary+'.sym')).read_text(), re.M)}
        self.mem = SliceableMemory(out7ffd=0x10)
        self.cpu = simulator(self.mem, config={'frame_duration': period, 'int_active': 36})
        self.cpu.set_tracer(self)
        self.r = self.cpu.registers
        self.chips, self.fault = chips, fault
        self.psg = [bytearray(16), bytearray(16)]
        self.psg[0][7], self.psg[1][7] = 0x40, 0x80
        self.chip = self.reg = 0
        self.tsfm_pro = tsfm_pro
        self.saa_selected = False
        self.yamaha = set()
        self.key = ''
        self.border = self.out7ffd = self.outfffd = self.outfe = 0
        self.out = []
        self.writes = []
        if load:
            self.place(0x6000, (BUILD / (binary+'.bin')).read_bytes())
            self.place(0xc000, (BUILD / 'music.bin').read_bytes())
            score = Path('res/music/paso.mod').read_bytes()
            self.mem.banks[4][:len(score)] = score
            player = (BUILD / 'mod.bin').read_bytes()
            self.mem.banks[6][:len(player)] = player
            midi = 'midi.bin' if binary == 'main' else 'test-midi.bin'
            player = (BUILD / midi).read_bytes()
            self.mem.banks[1][:len(player)] = player
            chips = 'chips.bin' if binary == 'main' else 'test-chips.bin'
            player = (BUILD / chips).read_bytes()
            self.mem.banks[7][:len(player)] = player
            song = Path('res/music/blues2.mid').read_bytes()
            self.mem.banks[3][:] = song[:16384]
            tail = self.labels['midi_tail'] - 0xc000
            self.mem.banks[4][tail:tail+len(song)-16384] = song[16384:]
            self.r[24] = self.labels['main']
            self.until('core.loop')

    def place(self, addr, data):
        self.mem[addr:addr+len(data)] = data

    def read_port(self, r, port):
        if port & 255 == 0xfe:
            v = 255
            for key in self.key:
                row, mask = KEYS[key]
                if not (port >> 8) & row:
                    v &= ~mask
            return v
        if port == 0xfffd and self.chips and self.reg < 16:
            if self.fault == 'missing' and self.chip == 1:
                return 255
            v = self.psg[self.chip][self.reg]
            if callable(self.fault):
                v = self.fault('read', self.chip, self.reg, v)
            if self.fault == 'stuck' and self.reg == 4:
                v &= 0xfe
            return v
        return 255

    def mount(self, image):
        self.disk = bytearray(image)
        # Intercept the ROM sector service with a private OUT followed by RET.
        self.mem.roms[1][0x3d13:0x3d16] = bytes([0xd3, 0x37, 0xc9])

    def write_port(self, r, port, value, offset):
        if port & 255 == 0x37 and hasattr(self, 'disk'):
            assert r[3] == 5 and r[27] == 1
            addr = r[6]*256+r[7]
            pos = (r[4]*16+r[5])*256
            assert 0 < r[2] <= 110 and addr + r[2]*256 <= 65536
            self.place(addr, self.disk[pos:pos+r[2]*256])
            track, sector = divmod(pos//256 + r[2], 16)
            self.place(0x5cf4, bytes([sector, track]))
            return
        self.out.append((r[25]+offset, port, value))
        if port == 0x7ffd:
            self.mem.out7ffd(value)
        elif port == 0xfffd:
            if self.tsfm_pro and value >= 0xf0:
                self.saa_selected = not (value & 8)
                self.chip = 1 - (value & 1)
            elif self.saa_selected:
                return
            elif value >= 254:
                self.chip = 255-value if self.chips == 2 else 0
            else:
                self.reg = 0 if self.fault == 'alias' and value == 2 else value
        elif port == 0xbffd and not self.saa_selected and self.chips and self.reg < 16:
            self.writes.append((self.chip, self.reg, value))
            if callable(self.fault):
                value = self.fault('write', self.chip, self.reg, value)
            self.psg[self.chip][self.reg] = value & (255 if self.chip in self.yamaha else MASKS[self.reg])

    def until(self, label, limit=1200000):
        target = self.labels[label] if isinstance(label, str) else label
        self.cpu.trace(self.r[24], target, limit, 0, 1, None, None, None, None, None)
        assert self.r[24] == target, (label, hex(self.r[24]), hex(self.r[12]), self.key)

    def val(self, label, n=1):
        a = self.labels[label]
        return int.from_bytes(bytes(self.mem[a:a+n]), 'little')

    def frame(self, key=''):
        self.key = key
        # A two-bank PCM file or a long MOD row can run in one dispatch.
        pump = self.val('core.pump', 2)
        budget = {self.labels['pcm.pump']:65000000, self.labels['mod_mixer.pump']:2400000}
        self.until('core.loop', budget.get(pump,1200000))
        assert self.r[27] == 2

    def press(self, key):
        self.frame(key)
        self.frame()

    def choose(self, index):
        diff = index-self.val('core.selected')
        for _ in range(abs(diff)):
            self.press('Q' if diff < 0 else 'A')
        assert self.val('core.selected') == index
        self.press('!')

    def option(self, offset=0):
        self.choose(self.val('core.split') + offset)

    def dac_menu(self, profile):
        self.choose(Root.DAC)
        for _ in range((profile-self.val('outputs.profile')) % 8):
            self.option()
        assert self.val('outputs.profile') == profile

    def screen(self):
        font = {bytes(self.mem[0x3c00+k*8:0x3c08+k*8]): chr(k) for k in range(32,128)}
        lines = []
        for y in range(24):
            p = 0x4000 + (y//8)*2048 + (y%8)*32
            lines.append(''.join(font.get(bytes(self.mem[p+x+i*256] for i in range(8)), '?')
                                 for x in range(32)))
        return '\n'.join(lines)


def saa_writes(z, pro):
    """Decode one complete SAA session including selection and mute."""
    addr, data = (0xfffd,0xbffd) if pro else (0x01ff,0x00ff)
    trace = [(p,v) for _,p,v in z.out if p != 0x7ffd]
    # Both interfaces use #FFFD for control, only TSFM Pro uses it for addresses.
    assert trace[0] == (0xfffd,0xf7) and trace[-1] == (0xfffd,0xff)
    trace = trace[1:-1]
    assert len(trace)%2 == 0
    assert all(p == (data if i%2 else addr) for i,(p,v) in enumerate(trace))
    writes = [(a[1],b[1]) for a,b in zip(trace[::2],trace[1::2])]
    valid = {*range(6), *range(8,14), 16,17,18,20,21,22,24,25,28}
    assert all(r in valid for r,v in writes)
    assert writes[-9:] == [(28,2),(24,0),(25,0)] + [(r,0) for r in reversed(range(6))]
    assert not z.saa_selected and not z.writes
    return writes
