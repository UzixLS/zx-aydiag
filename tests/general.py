"""GS firmware protocol and two Z80s connected by the actual command/data flags."""
from machine import Menu, BUILD, Spectrum, Root, CSimulator
from pathlib import Path


class Card:
    def __init__(self):
        self.border = self.out7ffd = self.outfffd = self.outfe = 0
        self.cpu = CSimulator(bytearray(65536))
        self.cpu.set_tracer(self)
        self.ram = self.cpu.memory
        self.ram[0x130:0x140] = b'Version 1.10    '
        self.flags = 0
        self.cmd = self.data = self.output = 0
        self.running = False
        self.agent_calls = 0
        self.pairs = []
        self.injection = None
        self.commands = []
        self.pending = []
        self.transfer = None
        self.streams = []
        self.volume = [0]*4
        self.fx = []
        self.rom = True
        self.corrupt = self.lost = self.no_response = False
        self.launches = 0
        self.position = 0
        self.signature = True
        self.write_byte = None
        self.page_count = 31

    def execute(self, steps=56):
        cpu = self.cpu
        cpu.trace(cpu.registers[24], 0, steps, 0, 0, None, None, None, None, None)
        if cpu.registers[24] == 0:
            self.running = False
            self.rom = not self.lost

    # The card side. Never implement an echo in Python.
    def read_port(self, r, port):
        port &= 255
        if port == 1:
            return self.cmd
        if port == 2:
            self.flags &= 1
            return self.data
        assert port == 4, hex(port)
        return self.flags | 0x7e

    def write_port(self, r, port, value, offset):
        port &= 255
        if port == 3:
            if not self.signature and self.agent_calls == 0:
                value ^= 1
            self.output = value
            self.flags |= 128
        elif port == 5:
            self.flags &= 128
            self.agent_calls += 1
        else:
            assert 6 <= port <= 9 and value < 64
            self.volume[port-6] = value

    def status(self):
        if self.running and not self.no_response:
            self.execute()
        return self.flags | 0x7e if self.rom else 255

    def get(self):
        value = self.output
        self.flags &= 1
        if self.pending:
            self.output = self.pending.pop(0)
            self.flags |= 128
        return value

    def answer(self, *values):
        self.output, *self.pending = values
        self.flags = 128

    def put(self, value):
        self.data = value
        self.flags |= 128
        if self.running or not self.rom:
            return
        if self.transfer is not None:
            self.flags = 0
            self.transfer.append(value)
            if self.write_byte is not None and len(self.transfer) == self.write_byte+3:
                size, base = self.transfer[0], int.from_bytes(self.transfer[1:3], 'little')
                assert not size and base == 0x5000
                self.ram[base:base+self.write_byte] = self.transfer[3:]
                if self.corrupt:
                    self.ram[base+1] ^= 0x40
                self.transfer = self.write_byte = None
        elif self.cmd in (0x18, 0x13) and self.address_pending:
            self.flags = 0
            self.address_pending = False
            self.address |= value << 8
            if self.cmd == 0x13:
                self.cpu.registers[24] = self.address
                self.launches += 1
                self.running = True

    def command(self, value):
        self.cmd = value
        self.flags |= 1
        if self.running:
            if self.flags & 128:
                self.pairs.append((self.cmd, self.data))
            if self.injection and self.agent_calls == 10:
                self.cmd ^= self.injection[0]
                self.data ^= self.injection[1]
                self.injection = None
            return
        if not self.rom:
            return
        self.commands.append(value)
        self.flags = 0
        if value in (0, 0xf3):
            self.pending = []
            self.transfer = None
        elif value == 0x23:
            self.answer(self.page_count)
        elif value in (0x20,0x21):
            self.answer(0, 0xc0 if value == 32 else 0x80, 15)
        elif value in (0x18,0x13):
            self.address = self.data
            self.address_pending = True
        elif value == 0x1a:
            self.answer(self.ram[self.address])
        elif value == 0x1b:
            self.address += 1
        elif value == 0x14:
            self.write_byte = self.data
            self.transfer = bytearray()
        elif value in (0x30,0x38):
            self.output = 1
        elif value == 0xd1:
            self.transfer = bytearray()
        elif value == 0xd2:
            self.streams.append(bytes(self.transfer))
            self.transfer = None
        elif 0x80 <= value <= 0x83:
            assert self.data == 1
            self.fx.append(value & 3)
        elif value == 0x3a:
            assert self.data == 255
        elif value == 0x31:
            assert self.data == 1
            self.position = 0
        elif value == 0x60:
            self.answer(self.position // 64)
        elif value == 0x61:
            self.answer(self.position % 64)
            self.position = (self.position+1) % (64*self.streams[-1][950])
        elif value == 0x64:
            self.answer(0x80,0x90,32,55)
        else:
            assert value == 0x32, hex(value)


class NativeGS(Spectrum):
    def __init__(self, **kw):
        self.card = Card()
        super().__init__(**kw)

    def until(self, label, limit=1200000):
        # A cold boot can take up to 600 interrupts on a large card.
        super().until(label, max(limit, 12000000))

    def read_port(self, r, port):
        if port & 255 == 0xbb:
            return self.card.status()
        if port & 255 == 0xb3:
            return self.card.get()
        return super().read_port(r, port)

    def write_port(self, r, port, value, offset):
        super().write_port(r, port, value, offset)
        if port & 255 == 0xbb:
            self.card.command(value)
        if port & 255 == 0xb3:
            self.card.put(value)


def hardware_gs():
    z = NativeGS()
    z.choose(Root.GS)
    assert not z.card.commands
    z.choose(Menu.GS_AUTO)
    assert 'OK' in z.screen() and not z.card.launches
    z.press(' ')
    z.choose(Menu.GS_CONFIG)
    assert all(t in z.screen() for t in ('Version 1.10', '1008', '992', '31'))
    z.card.ram[0x130] = 0
    z.press('!')
    assert 'UNKNOWN' in z.screen()
    z.press(' ')
    z.choose(Menu.SOUND)
    for _ in range(141):
        z.frame()
    assert z.card.fx == list(range(4)) and z.card.commands[-1] == 0x3a
    assert len(z.card.streams[0]) == 4096 and len(set(z.card.streams[0])) == 32
    z.press(' ')
    z.choose(Menu.MUSIC)
    for _ in range(500):
        if z.val('core.finished'):
            break
        z.frame()
    assert z.card.streams[-1] == Path('res/music/paso.mod').read_bytes()
    assert z.card.commands[-1] == 0x32 and z.val('core.finished') == 1
    assert z.val('general.seconds',2) > 0
    z.press(' ')
    z.mount((BUILD/'main.trd').read_bytes())
    z.mem[z.labels['disk_mode']] = 1
    z.choose(Menu.MUSIC)
    z.press('P')
    for _ in range(80):
        z.frame()
    assert z.card.streams[-1] == Path('res/music/toxic.mod').read_bytes()
    assert 'TOXIC.MOD' in z.screen() and z.val('general.row')
    z.press(' ')
    assert z.card.commands[-1] == 0x32
    z.press(' ')
    assert z.val('playlist.bank') == 0

    # A single-order module with E62 on row 4 wraps to row 1 twice.
    # B00 on row 12 then ends the pass.
    z = NativeGS()
    score = bytearray(Path('res/music/paso.mod').read_bytes())
    score[950] = 1
    score[952] = 1
    score[2108:3132] = bytes(1024)
    for row, effect in [(0,'0F02'), (1,'0E60'), (4,'0E62'), (12,'0B00')]:
        offset = 2108 + 16*row + 2
        score[offset:offset+2] = bytes.fromhex(effect)
    z.mem.banks[4][:len(score)] = score
    z.choose(Root.GS)
    z.choose(Menu.MUSIC)
    for _ in range(40):
        if z.val('general.active') != 1:
            break
        z.frame()
    assert z.val('general.active') == 3
    for row in [0,1,2,3,4,1,2,3,4,1,2,3,4,5,6,7,8,9,10,11,12]:
        z.card.position = row
        z.frame()
        assert z.val('general.row') == row and not z.val('core.finished')
    z.card.position = 0
    z.frame()
    assert z.val('core.finished') == 1 and z.card.commands[-1] == 0x32

    # The ROM may service a MOD row before acknowledging a volume read.
    class BusyGS(NativeGS):
        busy_until = 0

        def write_port(self, r, port, value, offset):
            super().write_port(r, port, value, offset)
            if port & 255 == 0xbb and value == 0x64:
                self.busy_until = r[25]+offset+336000  # 12 ms at 28 MHz

        def read_port(self, r, port):
            if port & 255 == 0xbb and r[25] < self.busy_until:
                return 0x7f
            return super().read_port(r, port)

    z = BusyGS(period=567264)
    z.choose(Root.GS)
    z.choose(Menu.MUSIC)
    for _ in range(40):
        z.frame()
    assert z.busy_until and z.val('general.row') and not z.val('core.finished')
    z.press(' ')
    assert z.card.commands[-1] == 0x32

    for flags in (0,1,128,129):
        z = NativeGS()
        z.card.status = lambda: flags
        z.choose(Root.GS)
        z.choose(Menu.GS_AUTO)
        assert z.val('core.finished') == 2 and 'no ACK' in z.screen()
        z.press(' ')
        assert not z.card.launches and 0xf3 not in z.card.commands

    # A truncated pattern/sample area must be rejected before the GS reset.
    z = NativeGS()
    z.mount((BUILD/'main.trd').read_bytes())
    z.mem[z.labels['disk_mode']] = 1
    slot = z.disk.index(b'PASO    MOD',0,2048)
    z.disk[(z.disk[slot+15]*16+z.disk[slot+14])*256+42] ^= 1
    z.choose(Root.GS)
    z.choose(Menu.MUSIC)
    assert 'Invalid file' in z.screen() and not z.card.commands
    z.press('P')
    assert z.card.streams == [] and 0xf3 in z.card.commands
    z.press(' ')
    assert not z.val('general.reset_needed')


def gs_link():
    for repeat in (False,True):
        z = NativeGS()
        z.choose(Root.GS)
        if repeat:
            z.option()
        z.choose(Menu.GS_BUS)
        assert not z.card.commands and 'RAM will be erased' in z.screen()
        z.press(' ')
        assert not z.card.commands
        z.choose(Menu.GS_BUS)
        z.card.injection = (0x08,0x20) if repeat else None
        z.press('!')
        assert z.card.running and z.card.launches == 1
        n = z.labels['link.agent_size']
        base = z.labels['link.agent_image']
        assert z.card.ram[0x5000:0x5000+n] == bytes(z.mem[base:base+n])
        for _ in range(300):
            if z.val('link.passes',2) == 1+repeat:
                break
            z.frame()
        assert z.val('link.passes',2) == 1+repeat
        assert z.val('link.transactions',4) == (1+repeat)*4372
        assert z.val('link.rate',2) > 0
        assert z.val('link.command_errors',4) == z.val('link.data_errors',4) == int(repeat)
        assert (z.val('link.cmd_mask'),z.val('link.data_mask')) == ((8,32) if repeat else (0,0))
        assert not z.val('link.timeouts') and not z.val('link.fault')
        assert z.card.running == repeat
        patterns = [0,255,85,170]+[1<<i for i in range(8)]+[255^(1<<i) for i in range(8)]
        assert z.card.pairs[:276] == [(x,x^255) for x in patterns+list(range(256))]
        assert len(set(z.card.pairs[276:4372])) == 4096
        z.press(' ')
        assert not z.card.running and z.card.rom
        assert z.card.commands[-1] == 0x23
    for problem in ('corrupt', 'signature', 'lost', 'no_response', 'watchdog'):
        z = NativeGS()
        z.choose(Root.GS)
        z.choose(Menu.GS_BUS)
        card = z.card
        if problem == 'corrupt':
            card.corrupt = True
        if problem == 'signature':
            card.signature = False
        z.press('!')
        if problem == 'corrupt':
            assert not card.launches and 'verify failed' in z.screen()
        elif problem == 'signature':
            assert not card.running and 'Invalid GS signature' in z.screen()
        elif problem == 'lost':
            card.lost = True
            z.press(' ')
            assert 'RESET GS REQUIRED' in z.screen()
        elif problem == 'no_response':
            card.no_response = True
            z.frame()
            assert z.val('core.finished') == 2 and z.val('link.timeouts')
        else:
            card.execute(6000000)
            assert not card.running and card.rom
    # Loss of the ROM on automatic completion must not count as success.
    z = NativeGS()
    z.choose(Root.GS)
    z.choose(Menu.GS_BUS)
    z.press('!')
    z.card.lost = True
    for _ in range(140):
        z.frame()
    assert z.val('core.finished') == 2 and 'RESET GS REQUIRED' in z.screen()
    z = Spectrum()
    z.choose(Root.GS)
    for kind in range(z.val('core.split')):
        z.choose(kind)
        if kind in (Menu.GS_BUS, Menu.GS_RAM, Menu.GENERATOR):
            z.press('!')
        assert z.val('core.finished') == 2
        z.press(' ')


class RamCard(Card):
    """Port 0 maps a 32 KiB bank. Page 1 shares its upper half with fixed RAM."""
    def __init__(self, pages=(2,4,5)):
        super().__init__()
        self.pages = pages
        self.boot()
        self.banks = {p: bytearray(32768) for p in (*pages,1)}
        self.page = None

    def boot(self):
        self.page_count = len(self.pages)
        self.ram[0x4000:0x4001+self.page_count] = bytes((*self.pages,1))

    def execute(self, steps=56):
        super().execute(steps)
        if not self.running and self.rom:
            self.boot()

    def write_port(self, r, port, value, offset):
        if port & 255:
            return super().write_port(r, port, value, offset)
        assert value in self.banks
        if self.page is not None:
            self.banks[self.page][:] = self.ram[0x8000:]
        self.page = value
        if value == 1:
            self.banks[1][0x4000:] = self.ram[0x4000:0x8000]
        self.ram[0x8000:] = self.banks[value]

    def status(self):
        # The host sleeps a frame between polls of a block command.
        if self.running and not self.no_response and self.cmd & 0xc0:
            self.execute(32000)
        return super().status()


def gs_ram():
    def start(repeat=False, pages=(2,4,5)):
        z = NativeGS()
        z.card = RamCard(pages)
        z.choose(Root.GS)
        if repeat:
            z.option()
        z.choose(Menu.GS_RAM)
        assert not z.card.commands and 'RAM will be erased' in z.screen()
        return z

    def run(z, passes=1):
        for _ in range((z.card.page_count+1)*28*passes):
            if z.val('core.finished') or z.val('gs_ram.passes',2) == passes:
                return
            z.frame()
        assert z.val('core.finished') or z.val('gs_ram.passes',2) == passes, z.screen()

    z = start()
    z.press(' ')
    assert not z.card.commands
    z.choose(Menu.GS_RAM)
    z.frame('!')
    card = z.card
    assert card.running and '128' in z.screen()
    # Check every byte after each write, independently of the agent's
    # readback. A hole in the ROM page list must not be accessed.
    blocks = [(p,a) for p in (2,4,5) for a in (0x8000,0xc000)] + [(1,0x8000)]
    for group in (blocks, [(1,0x4000)]):
        for phase in range(14):
            for page,base in group:
                assert z.val('gs_ram.phase') == phase
                assert z.val('gs_ram.area') == base>>8
                z.frame()
                assert card.page == page
                if phase % 2 == 0:
                    if phase < 10:
                        expected = bytes([(0,255,85,170,page)[phase//2]])*16384
                    elif phase == 10:
                        expected = b''.join(bytes([h])*256 for h in range(base>>8,(base>>8)+64))
                    else:
                        expected = bytes(range(256))*64
                    assert card.ram[base:base+16384] == expected
    assert z.val('core.finished') == 1 and 'RAM OK' in z.screen()
    assert not card.running and card.rom and card.commands[-10:-8] == [0x23,0x18]
    z.press('!')
    assert 'RAM will be erased' in z.screen() and card.launches == 1
    z.press('!')
    run(z)
    assert 'RAM OK' in z.screen() and card.launches == 2

    for changed in ((2,4), (2,3,5)):
        z = start()
        z.press('!')
        z.card.pages = changed
        run(z)
        assert z.val('core.finished') == 2 and 'GS page map changed' in z.screen()
        assert 'RAM OK' not in z.screen() and not z.val('general.reset_needed')

    z = start(True)
    z.press('!')
    run(z,2)
    assert z.val('gs_ram.passes',2) == 2 and z.card.launches == 1
    assert z.card.running and not z.val('core.finished')
    z.press(' ')
    assert not z.card.running and z.card.rom

    # A pair of mirrored banks passes all four constant fills.
    z = start(True)
    z.card.banks[5] = z.card.banks[2]
    z.press('!')
    run(z)
    assert z.val('core.finished') == 2 and z.val('gs_ram.phase') == 9
    assert 'RAM ERROR' in z.screen() and 'PAGE' in z.screen()
    assert '02 05' in z.screen() and z.val('gs_ram.passes',2) == 0
    z.frame()
    assert not z.card.running and z.card.launches == 1

    # Mirror either bank half onto fixed RAM. Stop the emulated CPU at
    # the probe read to make the aliased write visible in fixed RAM.
    for alias in (0x9100,0xd100):
        z = start()
        z.frame('!')
        if alias == 0xd100:
            z.frame()
        card = z.card
        execute = card.execute

        def mirror_fixed(steps=56):
            cpu = card.cpu
            probe = z.labels['gs_ram.agent.probe']
            cpu.trace(cpu.registers[24],probe,steps,0,0,None,None,None,None,None)
            if cpu.registers[24] == probe:
                card.ram[0x5100] = card.ram[alias]
                card.execute = execute

        card.execute = mirror_fixed
        z.frame()
        assert z.val('core.finished') == 2 and 'Page mirrors fixed RAM' in z.screen()
        assert not card.running and card.rom

    # A full cold boot on a 2 MiB card can take over ten seconds.
    z = start(pages=range(2,64))
    z.press('!')
    status = z.card.status
    waits = 510

    def cold_boot():
        nonlocal waits
        if not z.card.running and z.card.cmd == 0 and waits:
            waits -= 1
            return 0x7f
        return status()

    z.card.status = cold_boot
    z.press(' ')
    assert not waits and not z.val('general.reset_needed') and z.card.commands[-1] == 0x23

    # Flip a bit at the end of a bank, and in the original code area
    # after relocation. Both reports should identify the exact byte.
    for addr in (0xffff,0x5000):
        z = start(pages=(2,))
        z.press('!')
        for _ in range(56):
            if z.val('gs_ram.phase') == 1 and (z.val('gs_ram.area') == 0x40) == (addr == 0x5000):
                break
            z.frame()
        if addr == 0xffff:
            z.card.banks[2][-1] ^= 0x40
        else:
            assert z.card.cpu.registers[24] >= 0x8000
            z.card.ram[addr] ^= 0x40
        run(z)
        assert z.val('core.finished') == 2 and not z.card.running
        rows = z.screen().splitlines()
        assert 'RAM ERROR' in rows[13]
        assert [row[19:].strip() for row in rows[14:17]] == [f'{addr:04X}', '00 40', '40']

    for problem in ('map','corrupt','lost'):
        z = start()
        if problem == 'map':
            z.card.ram[0x4001] = 1
        elif problem == 'corrupt':
            z.card.corrupt = True
        z.press('!')
        if problem == 'lost':
            z.card.lost = True
            run(z)
            assert 'RESET GS REQUIRED' in z.screen() and 'RAM OK' not in z.screen()
        else:
            assert not z.card.launches
            assert ('Invalid GS page map' if problem == 'map' else 'verify failed') in z.screen()
        assert z.val('core.finished') == 2


def gs_synth():
    z = NativeGS()
    z.choose(Root.GS)
    z.choose(Menu.PIANO)
    card = z.card
    cpu = card.cpu

    def until(pc):
        cpu.trace(cpu.registers[24],pc,160,0,0,None,None,None,None,None)
        assert cpu.registers[24] == pc

    def samples(hz):
        # Observe each actual LD A,(BC) in the card CPU, including the
        # address driving its DAC. Check the phase change between ticks.
        start = z.labels['gs_audio.agent.sample']
        stride = z.labels['gs_audio.agent.voice_size']
        until(start)
        traces = [[] for _ in range(4)]
        for _ in range(64):
            begin = cpu.registers[25]
            for i,f in enumerate(hz):
                slot = start+2+i*stride
                before = int.from_bytes(card.ram[slot+1:slot+3],'little')
                until(slot+stride-1)
                phase = int.from_bytes(card.ram[slot+1:slot+3],'little')
                step = (phase-before)&65535
                assert abs(step*37500/65536-f) < 0.3
                assert cpu.registers[2] == 0x60+i and cpu.registers[3] == phase>>8
                traces[i].append(cpu.registers[0])
            until(start)
            assert cpu.registers[25]-begin == 320
        return traces

    z.frame('ASDF')
    assert all(card.volume)
    traces = samples([262,294,330,349])
    assert len(set(map(bytes,traces))) == 4
    z.frame('ADF')
    assert list(map(bool,card.volume)) == [True,False,True,True]
    samples([262,0,330,349])
    z.press(' ')
    assert card.rom and not card.running and not any(card.volume)

    z.choose(Menu.GENERATOR)
    assert not card.running
    z.press('!')
    assert card.running and card.launches == 2
    assert card.volume == [48,0,0,0]
    samples([1000,0,0,0])
    for shape in range(6):
        if shape:
            z.press('P')
        wave = bytes(card.ram[0x6000:0x6100])
        assert wave*4 == bytes(card.ram[0x6000:0x6400])
        assert wave == bytes(z.mem[z.labels['synth.wave']:z.labels['synth.wave']+256])
        if shape == 4:
            start = z.labels['gs_audio.agent.noise']
            until(start)
            begin = cpu.registers[25]
            until(start)
            assert cpu.registers[25]-begin == 320
        elif shape == 5:
            assert set(wave) == {128}
        elif shape == 1:
            assert set(wave) == {64,192}
        else:
            assert len(set(wave)) > 90
    z.press('P')
    z.press('A')
    for f in (1,31,440,1000,11733,16000):
        z.place(z.labels['gs_gen.frequency'],(f-1).to_bytes(2,'little'))
        z.press('P')
        assert z.val('synth.actual',2) == f
        samples([f,0,0,0])
    for _ in range(4):
        z.press('A')
    z.press('O')
    assert all(card.volume)
    z.press('A')
    z.press('P')
    seen = []
    for _ in range(160):
        if not seen or seen[-1] != card.volume:
            seen.append(card.volume[:])
        z.frame()
    assert [v.index(48) for v in seen] == [0,1,2,3]
    assert all(sum(v) == 48 for v in seen)
    for k in 'AA!':
        z.press(k)
    assert not card.running and 'Spacing' in z.screen()
    z.press('!')
    assert card.running and all(card.volume)
    samples([31]*4)
    z.press('!')
    z.press('P')
    samples([40]*4)
    z.press(' ')
    assert not card.running and 'SETUP >' in z.screen()
    z.press(' ')
    assert 'Ports' in z.screen() and 14 not in card.commands
    for test in (Menu.PIANO,Menu.GENERATOR):
        z = NativeGS()
        z.card.corrupt = True
        z.choose(Root.GS)
        z.choose(test)
        if test == Menu.GENERATOR:
            z.press('!')
        assert not z.card.launches and 'verify failed' in z.screen()
        assert z.val('core.finished') == 2

    # Losing the ROM on the final frequency must not report DONE or repeat.
    z = NativeGS()
    z.choose(Root.GS)
    z.option()
    z.choose(Menu.GENERATOR)
    for k in 'AAAAAAAA!!':
        z.press(k)
    z.card.lost = True
    z.place(z.labels['sweep.to'],(31).to_bytes(2,'little'))
    z.mem[z.labels['sweep.left']] = 1
    z.frame()
    assert z.val('core.finished') == 2 and 'RESET GS REQUIRED' in z.screen()
    assert 'DONE' not in z.screen() and 'RUNNING' not in z.screen()
    z.frame()
    assert z.card.launches == 1

    # Stop can also fail at either transition between the two panels.
    for entering in (False,True):
        z = NativeGS()
        z.choose(Root.GS)
        z.choose(Menu.GENERATOR)
        for k in ('!AAAAAAAA' if entering else 'AAAAAAAA!!'):
            z.press(k)
        assert z.card.running
        z.card.lost = True
        z.press('!' if entering else ' ')
        assert z.val('core.finished') == 2 and 'RESET GS REQUIRED' in z.screen()
        assert 'Signal generator' in z.screen()
        z.press(' ')
        assert z.val('core.state') == 1

    # Space is read directly from the matrix when A masks it.
    z = NativeGS()
    z.choose(Root.GS)
    z.choose(Menu.PIANO)
    z.frame('A')
    z.card.lost = True
    z.frame('A ')
    assert 'RESET GS REQUIRED' in z.screen()
    assert z.val('core.state') == 1 and 'ENTER Repeat' not in z.screen()
