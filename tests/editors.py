"""Keyboard-to-OUT tests for the write-only register editors."""
from machine import Menu, Root, Spectrum, saa_writes


def trace(z, start=0):
    return [(p,v) for _,p,v in z.out[start:]]


def enter_byte(z, value):
    start = len(z.out)
    high, low = f'{value:02X}'
    z.press('!')
    z.press(high)
    assert len(z.out) == start and z.val('hex_mode') == 2
    z.press(low)
    assert not z.val('hex_mode')
    return trace(z, start)


def saa_editor():
    regs = [*range(6), *range(8,14), 16,17,18,20,21,22,24,25,28]
    for pro in (False, True):
        z = Spectrum(tsfm_pro=pro)
        if pro:
            z.choose(Root.THEME)
        z.choose(Root.SAA)
        if pro:
            z.option()
        z.out.clear()
        z.choose(Menu.EDITOR)
        addr, data = (0xfffd,0xbffd) if pro else (0x01ff,0x00ff)
        assert z.saa_selected == pro
        assert 'WRITE ONLY' in z.screen() and 'Read' not in z.screen()
        assert ('TSFM Pro' if pro else 'SAM #xxFF') in z.screen()
        start = len(z.out)
        for k in 'Q!AQ!!':
            z.press(k)
        assert len(z.out) == start and 'Step #10' in z.screen()
        z.press('O')
        assert trace(z,start) == [(addr,0),(data,0xf0)]
        for i, reg in enumerate(regs):
            start = len(z.out)
            if i:
                z.press('A')
            assert len(z.out) == start
            row = 5+i%12
            assert z.mem[0x5800+32*row+2] == (0x28 if pro else 0x0f)
            if reg == 16:
                assert 'Page 2/2' in z.screen() and 'R0D' not in z.screen()
                assert 'R1C   01   00000001' in z.screen()
            value = (0xa5 ^ i) if reg != 28 else 1
            assert enter_byte(z,value) == [(addr,reg),(data,value)]
            assert f'R{reg:02X}   {value:02X}   {value:08b}' in z.screen().splitlines()[row]
        start = len(z.out)
        z.press('A')
        assert z.val('editor.index') == len(regs)
        for _ in range(9):
            z.press('Q')
        assert 'Page 1/2' in z.screen() and 'R00   A5' in z.screen()
        assert 'R0D   AE' in z.screen()
        z.press('!')
        z.press('A')
        assert len(z.out) == start
        z.press(' ')
        assert not z.val('hex_mode') and z.val('core.state') == 1
        writes = saa_writes(z,pro)
        init = writes[:writes.index((0,0xf0))]
        assert dict(init) == {reg:int(reg==28) for reg in regs}
        z.press('!')
        assert 'R00   00' in z.screen() and 'Step #01' in z.screen()
        z.press(' ')


def dac_editor():
    profiles = [[251],[221],[179],[223],[15,79],[251,79],[15,31,79,95],[241,243,249,251]]
    z = Spectrum()
    for profile, ports in enumerate(profiles):
        z.dac_menu(profile)
        z.out.clear()
        z.choose(Menu.EDITOR)
        assert 'WRITE ONLY' in z.screen() and 'Read' not in z.screen()
        sides = {1:'Mono',2:'A left     B right',4:'A/B left   C/D right'}
        assert sides[len(ports)] in z.screen()
        neutral = [(0xff00+p,128) for p in ports]
        enter = [(0xffbb,14)] if profile == 2 else []
        leave = [(0xffbb,0)] if profile == 2 else []
        assert trace(z) == enter + neutral
        for i,p in enumerate(ports):
            if i:
                z.press('A')
            value = (0,255,0x55,0xaa)[i]
            assert enter_byte(z,value) == [(0xff00+p,value)]
            row = z.screen().splitlines()[5+i]
            assert f'#{p:02X}   {value:02X}   {value:08b}  {chr(65+i)}' in row
        assert len(z.out) == len(enter) + len(ports)*2
        z.press('A')
        assert z.val('editor.index') == len(ports)
        z.press('P')
        assert trace(z,-1) == [(0xff00+ports[-1],(value+1)&255)]
        z.press(' ')
        assert trace(z,-len(ports)-len(leave)) == neutral + leave
        assert z.val('core.state') == 1 and z.val('outputs.profile') == profile
        z.press(' ')

    # The editor writes every port independently of the generator's mask.
    z.dac_menu(7)
    z.choose(Menu.GENERATOR)
    for k in 'AAAAAPP ':
        z.press(k)
    assert z.val('dac.channels') == 2
    z.choose(Menu.EDITOR)
    z.press('A')
    z.press('P')
    z.press(' ')
    z.choose(Menu.GENERATOR)
    assert z.val('dac.channels') == 2


def ula_editor():
    for night in (False, True):
        z = Spectrum()
        border = 0 if night else 7
        if night:
            z.choose(Root.THEME)
        z.choose(Root.ULA)
        for pin in (4,3):
            if pin == 3:
                z.option()
            z.out.clear()
            z.choose(Menu.EDITOR)
            assert 'WRITE ONLY' in z.screen() and f'Bit {pin}' in z.screen()
            high = border | (1 << pin)
            for value in (255,0,24 ^ (1 << pin),1 << pin):
                sent = border | (value & (1 << pin))
                assert enter_byte(z,value) == [(sent*256+254,sent)]
                assert f'#FE   {sent:02X}   {sent:08b}' in z.screen()
            for k in 'OP!F ':
                z.press(k)
            assert [v for _,p,v in z.out if p & 255 == 254] == [
                border, high, border, border, high, border, high, border]
            assert z.val('core.state') == 1 and not z.val('hex_mode')
