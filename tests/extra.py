"""Check both palettes and a longer run outside the held-key poll loop."""
from machine import Menu, Root, Spectrum


def themes():
    for night, attr, border in ((False, 0x38, 7), (True, 7, 0)):
        z = Spectrum()
        if night:
            z.choose(Root.THEME)
        z.out.clear()
        for device, count in enumerate([12, 5, 5, 5, 5, 6, 7, 6, 6]):
            z.choose(device)
            ports = z.screen().splitlines()[3]
            assert 'Ports' in ports
            for test in range(count):
                z.choose(test)
                assert z.val('core.state') == 2 and z.val('theme.index') == night
                assert 'Ports' not in z.screen()
                assert z.mem[0x5800+32] == attr
                assert max(z.mem[0x5800:0x5b00]) < 128
                assert all(v & 7 == border for _,p,v in z.out[-1000:] if p & 255 == 254)
                z.press(' ')
                assert z.val('core.state') == 1
                assert z.screen().splitlines()[3] == ports
            z.press(' ')
            assert z.val('core.selected') == device


def timing():
    for index, (period, clock, t) in enumerate([(69888,3500000,250), (70908,3546900,250),
            (71680,3584000,250), (141816,7000000,506), (283632,14000000,1002),
            (567264,28000000,1994)]):
        z = Spectrum(period=period)
        z.dac_menu(6)
        z.choose(Menu.GENERATOR)
        z.press('!')
        assert z.val('cpu_index') == index
        rate = z.val('synth.rate',2)
        assert abs(rate-clock/t) < 1 and z.val('synth.delta',2)==round(65536*1000/rate)
        z.out.clear()
        # With no key pressed, let the DI stream continue over several interrupts.
        z.cpu.trace(z.r[24], 0xffff, 200000, 0, 1, None, None, None, None, None)
        assert len(z.out) > 500 and {p for _,p,_ in z.out} == {0xff0f}
        assert {b[0]-a[0] for a,b in zip(z.out,z.out[1:])} == {t}
        z.press(' ')
        assert z.val('core.state') == 1 and z.val('synth.running') == 0


def live_edit():
    z = Spectrum()
    z.choose(Root.DAC)
    z.choose(Menu.GENERATOR)
    z.press('!')
    z.out.clear()
    z.press('P')
    assert {p for _,p,_ in z.out} == {0xfffb}
    assert z.val('synth.running') and z.val('waves.shape') == 1
    z.press('!')
    assert z.out[-1][2] == 128 and not z.val('synth.running')
    for _ in range(4):
        z.press('P')
    assert 'N/A' in z.screen()
    for _ in range(3):
        z.press('A')
    z.press('P')
    z.out.clear()
    z.press('!')
    assert {v for _,_,v in z.out[1:]} == {129}
    z.press(' ')
    z.press(' ')
    z.choose(Root.ULA)
    z.option()  # Tape Out
    z.choose(Menu.GENERATOR)
    z.press('A')
    for _ in range(25):
        z.press('O')
    z.out.clear()
    z.press('!')
    assert 60 <= sum(bool(v & 8) for _,_,v in z.out) <= 80
    z.press(' ')



def contention():
    from skoolkit.ccmiosimulator import CCMIOSimulator
    for device, tape in ((Root.ULA, False), (Root.ULA, True), (Root.DAC, False)):
        z = Spectrum(simulator=CCMIOSimulator)
        z.choose(device)
        if tape:
            z.option()
        z.choose(Menu.GENERATOR)
        z.out.clear()
        z.press('!')
        stamps = [t for t,_,_ in z.out[-275:]]
        assert z.val('cpu_index') == 1
        assert all(250 <= b-a <= 262 for a,b in zip(stamps,stamps[1:]))
        z.press(' ')
        assert z.val('core.state') == 1
