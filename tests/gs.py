"""Exercise the actual ZX port protocol with a delayed GS command latch."""
from machine import Menu, BUILD, Spectrum
from dac_music import wav_disk


COMMAND, DATA = 0xffbb, 0xffb3


class GeneralSound(Spectrum):
    def __init__(self):
        self.delay = 5
        self.commands = []
        self.pending = None
        self.covox = False
        self.samples = []
        self.polls = 0
        super().__init__()

    def write_port(self, r, port, value, offset):
        super().write_port(r, port, value, offset)
        if port == COMMAND:
            assert self.pending is None
            assert value == (0 if self.covox else 14)
            if self.covox:
                assert self.samples[-1] == 128
            self.commands.append(value)
            self.pending = value
            self.polls = 0
        elif port == DATA:
            assert self.pending is None and self.covox
            self.samples.append(value)

    def read_port(self, r, port):
        if port != COMMAND:
            return super().read_port(r, port)
        assert self.pending is not None
        self.polls += 1
        if self.polls <= self.delay:
            return 0x81
        self.covox = self.pending == 14
        self.pending = None
        return 0x80  # Bit 7 is independent of the command flag.

    def released(self):
        assert self.commands == [14,0]
        assert self.polls == self.delay + 1 and self.pending is None
        assert not self.covox and not self.val('outputs.active_ports',2)
        assert self.samples[0] == self.samples[-1] == 128
        assert len(set(self.samples)) > 1


def gs_covox():
    for mode in ('generator','sweep','editor','embedded','wav','mod'):
        z = GeneralSound()
        if mode in ('wav','mod'):
            z.mount(wav_disk() if mode == 'wav' else (BUILD/'main.trd').read_bytes())
            z.mem[z.labels['disk_mode']] = 1
        z.dac_menu(2)
        assert 'B3 (cmd BB)' in z.screen() and not z.commands
        if mode in ('generator','sweep'):
            z.choose(Menu.GENERATOR)
            if mode == 'sweep':
                for _ in range(z.val('fields.count')-1):
                    z.press('A')
                z.press('!')
            assert not z.commands
            z.press('!')
            for key in ('P','O','P'):
                z.press(key)
            assert z.commands == [14]
        elif mode == 'editor':
            z.choose(Menu.EDITOR)
            for key in '!5A':
                z.press(key)
            assert z.samples == [128,90]
        else:
            z.choose(Menu.MUSIC)
            assert z.val('playlist.valid')
            for _ in range(384):  # Paso has six orders of 64 rows
                if z.val('core.finished'):
                    break
                z.frame()
            assert z.val('core.finished')
            z.released()
        assert 'GS no ACK' not in z.screen()
        z.press(' ')
        z.released()  # No second release when backing out of a finished test.

    # A missing card must not trap the UI. Keep streaming on a direct B3
    # DAC, then clear the warning on an acknowledged restart.
    z = Spectrum()
    z.dac_menu(2)
    z.choose(Menu.GENERATOR)
    z.press('!')
    assert 'GS no ACK' in z.screen() and z.val('synth.running')
    assert len({v for _,p,v in z.out if p == DATA}) > 64
    z.press('!')
    assert [v for _,p,v in z.out if p == COMMAND] == [14,0]
    read = z.read_port
    z.read_port = lambda r, port: 0 if port == COMMAND else read(r,port)
    z.cpu.set_tracer(z)
    z.press('!')
    assert 'GS no ACK' not in z.screen() and z.val('synth.running')
    z.press(' ')
    assert z.val('core.state') == 1
    assert [v for _,p,v in z.out if p == COMMAND] == [14,0,14,0]
