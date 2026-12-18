"""Faults that a simple model with a single read/write path cannot cover."""
from machine import Root, Spectrum


def probe_faults():
    for bad in (0, 2):
        for missing in (0, 1):
            def fault(op, chip, reg, value):
                return 255 if op == 'read' and (chip == missing or reg == bad) else value
            for kind in (0, 1, 2, 3):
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
                if kind != 1:
                    assert z.val('check.phase') == (kind or 3)

    # Even a transient read error in discovery must survive a successful retry.
    def once(op, chip, reg, value):
        if op == 'read' and not chip and reg == 2 and value == 0xaa:
            z.fault = None
            return value ^ 1
        return value
    z = Spectrum(fault=once)
    z.choose(Root.AY)
    z.choose(1)
    assert z.val('check.delta') == 1 and 'FIRST ERROR' in z.screen()


def mixer_guard():
    def unreadable(op, chip, reg, value):
        return 255 if op == 'read' else value

    for mode in range(3):
        for kind in range(11):
            z = Spectrum(fault=unreadable)
            z.choose(Root.AY)
            for _ in range(mode):
                z.option()
            z.choose(kind)
            if kind == 7:
                z.press('!')
            for _ in range(85 if kind <= 4 else 3):
                z.frame()
            if kind <= 4:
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
    z.choose(0)
    for _ in range(85):
        z.frame()
    assert z.psg[0][7] == 0x40 and z.val('check.delta') == 128
    assert z.val('check.badreg') == 7 and 'FIRST ERROR' in z.screen()


def selector_scope():
    for kind in range(11):
        z = Spectrum()
        z.psg[1][8] = 13
        saved = z.psg[1].copy()
        z.choose(Root.AY)
        z.option()  # SINGLE
        z.choose(kind)
        if kind == 7:
            z.press('!')
        for _ in range(35):
            z.frame()
        z.press(' ')
        selected = any(p == 0xfffd and v == 0xfe for _,p,v in z.out)
        assert selected == (kind == 4)  # Only the explicit TurboSound test.
        if kind != 4:
            assert all(c == 0 for c,_,_ in z.writes)
            assert z.psg[1] == saved


def repeat_unavailable():
    for count, kind in [(0,5), (1,6), (0,9)]:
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
