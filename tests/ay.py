"""Faults that a simple model with a single read/write path cannot cover."""
from machine import Menu, Root, Spectrum


class Readback(Spectrum):
    """Model the data latch independently of the stored register bits."""
    immediate = False
    outside = 0x15
    expanded = False
    banks = False
    mode = 0
    other = 0

    def write_port(self, r, port, value, offset):
        if port == 0xfffd:
            self.immediate = False
        if port == 0xbffd:
            assert 0 <= self.reg < 14
            self.immediate = True
            if self.expanded and self.reg == 13:
                mode = value & 0xf0
                assert mode in (0,0xa0,0xb0)
                if self.banks and bool(mode) != bool(self.mode):
                    self.psg[self.chip][:] = bytes(16)
                    self.other = 0
                self.mode = mode
            if self.banks and self.mode == 0xb0 and self.reg == 0:
                self.other = value
                return
        super().write_port(r, port, value, offset)

    def read_port(self, r, port):
        if port == 0xfffd:
            if self.reg == 0x15:
                return self.outside
            if self.expanded and self.reg == 13:
                return self.mode | self.psg[self.chip][13]
            if self.banks and self.mode == 0xb0 and self.reg == 0:
                return self.other
            if self.chip in self.yamaha and self.reg in (1,3,5) and not self.immediate:
                if self.psg[self.chip][self.reg] == 255:
                    return 15
        return super().read_port(r, port)


def signatures():
    z = Readback()
    z.yamaha = {1}
    z.choose(Root.AY)
    z.choose(Menu.CONFIG)
    assert 'AY-3-891x' in z.screen() and 'YM2149' in z.screen()
    assert '1F 0F/0F 0F/0F 15' in z.screen() and 'KC89C72?' not in z.screen()
    assert 'FF 1F/1F FF/0F' in z.screen() and 'AVR-AY?' not in z.screen()
    assert not any(psg[10] for psg in z.psg)

    # Full byte readback even after re-addressing is ambiguous. A floating
    # bus also looks like the KC89C72 result on the original test board.
    z = Spectrum()
    z.yamaha = {1}
    z.choose(Root.AY)
    z.choose(Menu.CONFIG)
    assert 'FF KC89C72?' in z.screen() and 'FF/FF FF AVR-AY?' in z.screen()

    # The #1F test still identifies Yamaha with masked #FF on both reads.
    def masked_ff(op, chip, reg, value):
        if op == 'read' and value == 255:
            return {1:15,3:15,5:15,10:31}.get(reg, value)
        return value
    z = Spectrum(1, masked_ff)
    z.yamaha = {0}
    z.choose(Root.AY)
    z.choose(Menu.CONFIG)
    assert 'YM2149' in z.screen() and '1F 1F/1F 0F/0F' in z.screen()

    # A single inconsistent channel must not decide the family.
    z = Spectrum(1, lambda op,c,r,v: 31 if op=='read' and r == 3 and v == 15 else v)
    z.choose(Root.AY)
    z.choose(Menu.CONFIG)
    assert 'UNKNOWN' in z.screen()


def extended_probe():
    for banks in (False, True):
        z = Readback(1)
        z.expanded = True
        z.banks = banks
        z.choose(Root.AY)
        z.option(3)
        assert 'RESET ONCE' in z.screen()
        z.choose(Menu.AUTO)
        for _ in range(35):
            z.frame()
        assert not any(r == 13 and v >= 0xa0 for _,r,v in z.writes)
        z.press(' ')
        z.psg[0][0] = 123
        z.psg[0][7] = 0x76
        z.option(2)
        z.choose(Menu.CONFIG)
        assert ('AY8930' in z.screen()) == banks
        assert not z.mode and not z.val('model.arm') and z.psg[0][0] == 123
        assert z.psg[0][7] == 0x76
        assert any(r == 13 and v == 0xb0 for _,r,v in z.writes)
        z.writes.clear()
        for _ in range(8):
            z.frame()
        assert ('AY8930' in z.screen()) == banks
        assert not any(r == 13 for _,r,v in z.writes)

    # Configuration performs another cross-write after identifying both
    # chips. Its test patterns must not undo the restored register images.
    for armed in (False, True):
        z = Readback(2)
        z.expanded = z.banks = True
        z.choose(Root.AY)
        if armed:
            z.option(3)
        z.option(2)
        for chip, (period, mixer, shape) in zip(z.psg, [(123,0x76,9), (101,0x85,12)]):
            chip[0], chip[7], chip[13] = period, mixer, shape
        z.writes.clear()
        z.choose(Menu.CONFIG)
        assert z.screen().count('AY8930') == (2 if armed else 0)
        assert not z.val('check.errors', 2)
        assert [(p[0],p[7],p[13]) for p in z.psg] == [(123,0x76,9), (101,0x85,12)]
        assert {c for c,r,v in z.writes if r == 13 and v == 0xb0} == ({0,1} if armed else set())
        z.writes.clear()
        for _ in range(8):
            z.frame()
        assert [p[0] for p in z.psg] == [123,101]
        assert not any(r == 13 for _,r,v in z.writes)


def probe_faults():
    for bad in (0, 2):
        for missing in (0, 1):
            def fault(op, chip, reg, value):
                return 255 if op == 'read' and (chip == missing or reg == bad) else value
            for kind,phase in ((Menu.AUTO,3), (Menu.CONFIG,1), (Menu.REGISTERS,2), (Menu.ADDRESS,3)):
                z = Spectrum(fault=fault)
                z.choose(Root.AY)
                z.choose(kind)
                for _ in range(50):
                    if z.val('core.finished'):
                        break
                    z.frame()
                assert z.val('core.finished') and z.val('ay.active') == 2-missing
                assert 'PASS' not in z.screen() and 'FIRST ERROR' in z.screen()
                assert z.val('check.badchip') == 2-missing
                assert z.val('check.badreg') == bad
                assert z.val('check.expected') == 0x55 and z.val('check.actual') == 255
                assert z.val('check.phase') == phase

    # Even a transient read error in discovery must survive a successful retry.
    def once(op, chip, reg, value):
        if op == 'read' and not chip and reg == 2 and value == 0xaa:
            z.fault = None
            return value ^ 1
        return value
    z = Spectrum(fault=once)
    z.choose(Root.AY)
    z.choose(Menu.CONFIG)
    assert z.val('check.delta') == 1 and 'FIRST ERROR' in z.screen()


def mixer_guard():
    def unreadable(op, chip, reg, value):
        return 255 if op == 'read' else value

    for mode in range(3):
        for kind in range(12):
            z = Spectrum(fault=unreadable)
            z.choose(Root.AY)
            for _ in range(mode):
                z.option()
            z.choose(kind)
            if kind == Menu.GENERATOR:
                z.press('!')
            digital = kind in (Menu.AUTO, Menu.CONFIG, Menu.REGISTERS, Menu.ADDRESS, Menu.TURBOSOUND)
            for _ in range(85 if digital else 3):
                z.frame()
            if digital:
                assert 'PASS' not in z.screen() and z.val('check.errors', 2)
            z.press(' ')
            assert [psg[7] for psg in z.psg] == [0x40,0x80]
            assert all(reg != 7 for _,reg,_ in z.writes)
            assert all(not any(psg[8:11]) for psg in z.psg)

    # Both register echoes work, but the direction changes between reads.
    def unstable(op, chip, reg, value):
        if op == 'read' and reg == 7 and not chip:
            z.fault = None
            return value ^ 128
        return value
    z = Spectrum(fault=unstable)
    z.choose(Root.AY)
    z.choose(Menu.AUTO)
    for _ in range(85):
        z.frame()
    assert z.psg[0][7] == 0x40 and z.val('check.delta') == 128
    assert z.val('check.badreg') == 7 and 'FIRST ERROR' in z.screen()


def selector_scope():
    for kind in range(12):
        z = Spectrum()
        z.psg[1][8] = 13
        saved = z.psg[1].copy()
        z.choose(Root.AY)
        z.option()  # SINGLE
        z.choose(kind)
        if kind == Menu.GENERATOR:
            z.press('!')
        for _ in range(35):
            z.frame()
        z.press(' ')
        selected = any(p == 0xfffd and v == 0xfe for _,p,v in z.out)
        assert selected == (kind == Menu.TURBOSOUND)  # Only the explicit TurboSound test.
        if kind != Menu.TURBOSOUND:
            assert all(c == 0 for c,_,_ in z.writes)
            assert z.psg[1] == saved


def repeat_unavailable():
    for count, kind in [(0,Menu.SOUND), (1,Menu.COMPARE), (0,Menu.MUSIC)]:
        z = Spectrum(count)
        z.choose(Root.AY)
        z.option(2)
        z.choose(kind)
        assert 'Check device selection' in z.screen() and 'ENTER' in z.screen()
        z.out.clear()
        for _ in range(10):
            z.frame()
        assert not z.out and z.val('core.repeat')
        z.chips = 2
        z.press('!')
        assert not z.val('core.finished') and 'Check device' not in z.screen()
        z.press(' ')
        assert z.val('core.state') == 1 and z.val('core.repeat')
