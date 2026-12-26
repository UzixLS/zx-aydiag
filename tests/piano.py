"""Real keyboard matrix, hardware pitches, note stealing and DAC routing."""
from machine import Menu, Root, Spectrum, saa_writes
from chips import CLOCKS, Hardware, INTERFACES
from dac_music import PORTS
from general import NativeGS


OUTPUTS = {0:(0xfffb,), 1:(0xffdd,), 2:(0xffb3,), 3:(0xffdf,), **PORTS}
KEYS = 'AWSEDFTGYHUJK'


def dac_sound():
    for profile,ports in OUTPUTS.items():
        z = Spectrum()
        z.dac_menu(profile)
        z.mem[z.labels['waves.shape']] = 4
        z.mem[z.labels['waves.amplitude']] = 0
        z.mem[z.labels['dac.scan']] = 1
        z.choose(Menu.SOUND)
        for i,port in enumerate(ports):
            for hz in (440,1000):
                assert z.val('synth.actual',2) == hz
                assert 'Channel         '+chr(65+i) in z.screen()
                z.out.clear()
                z.frame()
                trace = [(t,p,v) for t,p,v in z.out if v != 128 and p != 0xffbb]
                assert {p for _,p,_ in trace} == {port}
                assert len(trace) > 6500 and max(v for _,_,v in trace) == 191
        assert z.val('core.finished') == 1
        assert z.val('waves.shape') == 4 and z.val('waves.amplitude') == 0
        assert z.val('dac.scan') and not z.val('outputs.active_ports',2)
        assert all(next(v for _,p,v in reversed(z.out) if p == port) == 128 for port in ports)
        z.press(' ')
        z.option(1)
        z.choose(Menu.SOUND)
        for _ in range(2*len(ports)+1):
            z.frame()
        assert z.val('core.again') and not z.val('dac_listen.position')
        z.press(' ')
        assert not z.val('outputs.active_ports',2)


def held(z):
    p = z.labels['piano.owner']
    return {i:v for i,v in enumerate(z.mem[p:p+13]) if v != 255}


def chord(z, voices):
    assert z.val('piano.voices') == voices
    assert z.val('piano.base') == 60
    z.frame('H')
    assert held(z) == {9:0}
    z.frame()
    z.frame(KEYS[:voices])
    original = held(z)
    assert sorted(original) == list(range(voices))
    assert sorted(original.values()) == list(range(voices))
    if voices < 13:
        z.frame(KEYS[:voices+1])
        assert held(z) == {**{i:i for i in range(1,voices)}, voices:0}
        z.frame(KEYS[:voices])
        assert held(z) == original
    z.frame(KEYS[:voices]+'P')
    assert not held(z) and z.val('piano.base') == 72
    z.frame(KEYS[:voices])
    assert not held(z)
    z.frame()
    z.frame('W')
    z.frame('W!')
    assert not held(z)
    z.frame()
    z.frame('AS')
    z.frame('AS ')
    assert z.val('core.state') == 1


class BouncingKey(Spectrum):
    """Change the H/Enter row between individual IN instructions."""
    reads = None

    def read_port(self, r, port):
        if port == 0xbffe and self.reads:
            return self.reads.pop(0)
        return super().read_port(r, port)


def transitions():
    for device in (Root.ULA,Root.DAC):
        z = BouncingKey()
        z.choose(device)
        z.choose(Menu.PIANO)
        # A short H pulse between the initial scan and the next frame
        # must not leave the pump waiting for a release already seen.
        z.reads = [0xff,0xef]
        z.frame()
        for _ in range(3):
            z.frame()
        assert not held(z) and not z.val('synth.running')
        # Enter arrives just after the navigation key was read.
        z.reads = [0xef,0xee]
        z.frame('H')
        z.frame('H!')
        assert not held(z) and not z.val('core.idle')
        z.frame()
        z.frame('H')
        assert held(z)
        z.frame('H ')
        assert not z.val('synth.running') and z.val('core.state') == 1


def sustained():
    # Measure output edges over many complete keyboard polls. Checking
    # a phase increment alone misses gaps between blocks of samples.
    for period,clock in CLOCKS:
        for device,port,threshold in [(Root.ULA,0xfffe,16),(Root.DAC,0xfffb,128)]:
            z = Spectrum(period=period)
            z.choose(device)
            z.choose(Menu.PIANO)
            z.frame('H')
            z.out.clear()
            for _ in range(40):
                z.frame('H')
            wave = [(t,v) for t,p,v in z.out if p == port]
            edges = [t for (_,a),(t,b) in zip(wave,wave[1:]) if a < threshold <= b]
            assert len(edges) > 300
            hz = clock*(len(edges)-1)/(edges[-1]-edges[0])
            assert abs(hz-440) < 1, (device,clock,hz)
            z.frame()
            z.press(' ')
            assert z.val('core.state') == 1


def keyboards():
    transitions()
    sustained()
    for chips in (1,2):
        z = Spectrum(chips)
        z.choose(Root.AY)
        z.choose(Menu.PIANO)
        z.frame('H')
        assert abs(110841/int.from_bytes(z.psg[0][:2], 'little')-440) < 1
        z.frame()
        z.frame('ASDFGH'[:chips*3])
        for i in range(chips):
            assert all(z.psg[i][8:11]) and z.psg[i][7]&192 == 64<<i
        z.frame()
        chord(z, chips*3)
        assert all(not any(psg[8:11]) for psg in z.psg)

    for pro in (False,True):
        z = Spectrum(tsfm_pro=pro)
        z.choose(Root.SAA)
        if pro:
            z.option()
        z.out.clear()
        z.choose(Menu.PIANO)
        chord(z,6)
        writes = saa_writes(z,pro)
        assert {r for r,v in writes if r < 6 and v} == set(range(6))
        assert abs(15625*2**(dict(writes)[16]&7)/(511-dict(writes)[8])-523) < 3

    for device,via_ay in INTERFACES:
        z = Hardware(device,via_ay)
        z.choose(Menu.PIANO)
        z.frame('H')
        assert abs(z.pitch()-440) < 1
        z.frame()
        n = {Root.TSFM:6,Root.SID:3,Root.OPL3:13}[device]
        z.frame(KEYS[:n])
        if device == Root.TSFM:
            assert all(z.gates)
        elif device == Root.SID:
            assert all(x&1 for x in z.registers[0][4:19:7])
        else:
            assert sum(bool(x&32) for bank in z.registers for x in bank[176:185]) == n
        z.frame()
        chord(z,n)
        z.silent()

    for tape,bit in [(False,16),(True,8)]:
        z = Spectrum()
        z.choose(Root.ULA)
        if tape:
            z.option()
        z.choose(Menu.PIANO)
        z.frame('H')
        assert z.val('synth.actual',2) == 440
        z.out.clear()
        z.frame('HK')
        assert {v for _,p,v in z.out if p & 255 == 254} == {7,7|bit}
        assert z.val('synth.actual',2) == 523
        z.frame('H')
        assert z.val('synth.actual',2) == 440
        z.frame()
        chord(z,1)
        assert not z.val('synth.running') and z.out[-1][2] == 7

    for profile,ports in OUTPUTS.items():
        z = Spectrum()
        z.dac_menu(profile)
        z.choose(Menu.PIANO)
        z.frame('H')
        z.out.clear()
        z.frame('H')
        wave = [(t,v) for t,p,v in z.out if p == ports[0]]
        assert len(wave) == 140 and {b[0]-a[0] for a,b in zip(wave,wave[1:])} == {502}
        assert all(v == 128 for _,p,v in z.out if p != ports[0])
        assert abs(z.val('synth.delta',2)*z.val('synth.rate',2)/65536-440) < 0.1
        z.frame('ASDF'[:len(ports)])
        z.out.clear()
        z.frame('ASDF'[:len(ports)])
        assert {p for _,p,_ in z.out} == set(ports)
        assert len({bytes(v for _,p,v in z.out if p==port) for port in ports}) == len(ports)
        z.frame()
        chord(z,len(ports))
        assert all(next(v for _,p,v in reversed(z.out) if p==port) == 128 for port in ports)

    z = NativeGS()
    z.choose(Root.GS)
    z.choose(Menu.PIANO)
    chord(z,4)
    assert z.card.rom and not z.card.running and not any(z.card.volume)
