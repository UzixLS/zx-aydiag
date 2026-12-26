"""Wire-level MIDI tests. The reference SMF parser runs on the host."""
import struct
import sys

from machine import Menu, BUILD, Root, Spectrum

sys.path.insert(0, 'tools')
from add_music import add_tracks, classify, midi_events

MUSIC = BUILD.parent/'res/music'
DISK = BUILD/'main.trd'
RESET = b'\xff' + b''.join(bytes([0xb0+c, cc, 0]) for c in range(16) for cc in (120, 121, 123))


def cleanup(channels, sounding=()):
    result = bytearray()
    for c in channels:
        result.extend([0xb0+c, 64, 0])
        for channel, pitch in sounding:
            if channel == c:
                result.extend([0x80+c, pitch, 0])
        result.extend([0xb0+c, 123, 0, 0xb0+c, 120, 0, 0xe0+c, 0, 64])
    return bytes(result)


def uart(z, bit_time=113, closed=True, port=0):
    """Decode only R14 writes, leaving out the saved latch and idle set-up."""
    data = [(t, v) for t, p, v in z.out if p == 0xbffd]
    assert data[0][1] == (port & 0xfa) | 4
    samples = data[2:-2] if closed else data[2:]
    assert samples and len(samples) % 10 == 0
    decoded = bytearray()
    for i in range(0, len(samples), 10):
        frame = samples[i:i+10]
        assert all(t == frame[0][0]+j*bit_time for j, (t, _) in enumerate(frame))
        if i:
            assert frame[0][0] >= samples[i-1][0] + bit_time
        assert all(v & 0xfb == port & 0xfa for _, v in frame)
        bits = [(v >> 2) & 1 for _, v in frame]
        assert bits[0] == 0 and bits[-1] == 1
        decoded.append(sum(b << j for j, b in enumerate(bits[1:-1])))
    return bytes(decoded)


def idle(z):
    assert not z.val('midi_port.active')
    first = z.labels['midi_tx.held']
    assert not any(z.mem[first:first+2048])


def midi_uart():
    from skoolkit.ccmiosimulator import CCMIOSimulator
    for index, (period, hz, bit_time) in enumerate([
            (69888, 3500000, 112), (70908, 3546900, 113), (71680, 3584000, 114),
            (141816, 7000000, 224), (283632, 14000000, 448), (567264, 28000000, 896)]):
        assert abs(hz / bit_time / 31250 - 1) < 0.007
        for device in range(3):
            z = Spectrum(period=period)
            assert z.val('cpu_index') == index
            z.chip = 1  # 128 std must not force a chip selection.
            z.psg[0][7], z.psg[0][14] = 0x85, 0x93
            z.psg[1][7], z.psg[1][14] = 0x4a, 0x6e
            original = list(map(bytes, z.psg))
            chip = 0 if device == 1 else 1
            z.choose(Root.MIDI)
            z.out.clear()
            for _ in range(device):
                z.option()
            assert not z.out
            z.choose(Menu.SOUND)
            assert z.chip == chip and z.psg[chip][7] == original[chip][7] | 64
            z.press(' ')
            assert {p for _,p,v in z.out} == {0xfffd, 0xbffd}
            selectors = [v for _,p,v in z.out if p == 0xfffd and v >= 254]
            assert selectors == ([256-device, 255] if device else [])
            assert all(c == chip and reg in (7,14) for c,reg,v in z.writes)
            assert uart(z, bit_time, port=original[chip][14]) == (
                bytes.fromhex('C0 00 90 3C 64') + cleanup([0], [(0,60)]))
            assert original == z.psg and z.chip == (0 if device else 1)
            idle(z)
            z.press(' ')
            assert z.mem[0x5b5c] == 16
    z = Spectrum(simulator=CCMIOSimulator)
    z.choose(Root.MIDI)
    z.out.clear()
    z.choose(Menu.MUSIC)
    for _ in range(120):
        z.frame()
    z.press(' ')
    assert uart(z).startswith(RESET)


class Sam(Spectrum):
    """TE is low while ACK is pending. RF blocks writes, even after ACK."""
    ack = 0xfe
    busy = False
    waiting = False
    reads = 0

    def read_port(self, r, port):
        if port == 0xa1cf:
            self.reads += 1
            return (0 if self.waiting else 128) | (64 if self.busy else 0)
        if port == 0xa0cf:
            assert self.waiting
            self.waiting = False
            self.ack_time = r[25]
            return self.ack
        return super().read_port(r, port)

    def write_port(self, r, port, value, offset):
        if port == 0xa1cf:
            assert value in (255, 63)
            self.waiting = value == 63 and self.ack is not None
        if port == 0xa0cf:
            assert not self.busy and not self.waiting
        super().write_port(r, port, value, offset)

    def tx(self):
        return bytes(v for t,p,v in self.out if p == 0xa0cf)


def select_sam(z):
    z.choose(Root.MIDI)
    z.out.clear()
    for _ in range(3):
        z.option()
    assert not z.out and '#A1CF #A0CF' in z.screen()


def midi_parallel():
    for period, hz in ((70908,3546900), (567264,28000000)):
        z = Sam(period=period)
        select_sam(z)
        z.choose(Menu.SOUND)
        assert z.tx() == bytes.fromhex('C0 00 90 3C 64')
        z.press(' ')
        assert [v for t,p,v in z.out if p == 0xa1cf] == [255, 63, 255]
        assert 0 < z.ack_time-z.out[1][0] < hz/1000
        assert all(p in (0xa1cf,0xa0cf) for t,p,v in z.out)
        assert min(b[0]-a[0] for a,b in zip(z.out,z.out[1:])) >= hz * 3.5e-6
        assert z.tx()[5:] == cleanup([0], [(0,60)])
        idle(z)
    for ack, busy in ((None,False), (0,False), (0xfe,True)):
        z = Sam()
        z.ack, z.busy = ack, busy
        select_sam(z)
        z.option(1)
        z.choose(Menu.SOUND)
        assert z.val('core.finished') == 2 and not z.val('midi_port.active')
        assert ('TX timeout' if busy else 'no ACK') in z.screen()
        assert 0 < z.reads <= 260 and not z.tx()
        z.frame()
        assert z.out[-1][1:] == (0xa1cf,255)
        z.ack, z.busy = 0xfe, False
        z.press('!')
        assert z.tx() and z.val('core.finished') == 0
        z.busy = True
        for _ in range(12):
            z.frame()
        assert z.val('core.finished') == 2 and 'TX timeout' in z.screen()
        idle(z)
        z.press(' ')
        assert z.val('core.state') == 1


def finish(z, budget=8000):
    for _ in range(budget):
        if z.val('core.finished'):
            assert z.val('core.finished') == 1, z.screen()
            idle(z)
            return
        z.frame()
    raise AssertionError(z.screen())


def midi_scenarios():
    z = Sam()
    select_sam(z)
    z.choose(Menu.SOUND)
    finish(z, 400)
    def note(c, pitch, velocity=100):
        return bytes([0x90+c,pitch,velocity,0x80+c,pitch,0])
    sound = bytearray([0xc0,0])
    for key in [60,62,64,65,67,69,71,72,71,69,67,65,64,62,60]:
        sound += note(0,key)
    for velocity in (16,32,64,96,127):
        sound += note(0,60,velocity)
    for pan in (0,127,64):
        sound += bytes([0xb0,10,pan]) + note(0,60)
    sound += bytes.fromhex('E0 00 40 90 3C 64')
    for bend in (96,127,96,64,32,0,32,64):
        sound += bytes([0xe0,0,bend])
    assert z.tx() == sound + bytes.fromhex('80 3C 00') + cleanup([0])
    z.press(' ')
    z.out.clear()
    z.choose(Menu.MIDI_CHANNEL)
    assert 'Acoustic grand piano' in z.screen()
    assert z.val('midi_view.previous') > 0
    for _ in range(360):
        z.frame()
    assert 'Standard drum kit' in z.screen()
    assert z.mem[z.labels['midi_view.previous']+9] > 0
    finish(z, 700)
    channels = bytearray()
    for c, program in enumerate([0,8,12,16,24,32,40,46,48,0,56,60,65,73,80,104]):
        channels += bytes([0xc0+c,program])
        for pitch in ([36,38,42,49] if c == 9 else [60,64,67,72]):
            channels += note(c,pitch)
    assert z.tx() == channels + cleanup(range(16))


def midi_pan_stop():
    for index, pan in ((19,None), (20,0), (21,127), (22,64)):
        z = Sam()
        select_sam(z)
        z.choose(Menu.SOUND)
        for _ in range(400):
            if z.val('scenario.index') == index:
                break
            z.frame()
        assert z.val('scenario.index') == index
        if pan is not None:
            assert z.tx().endswith(bytes([0xb0,10,pan,0x90,60,100]))
        z.out.clear()
        z.press(' ')
        idle(z)
        z.choose(Menu.PIANO)
        z.frame('A')
        sent = z.tx()
        assert sent.endswith(bytes.fromhex('C0 00 90 3C 64'))
        assert sent.count(bytes.fromhex('B0 0A 40')) == (pan in (0,127))
        assert sent.count(bytes.fromhex('80 3C 00')) == 1

    z = Sam()
    select_sam(z)
    z.choose(Menu.MIDI_MANUAL)
    for key in 'AAAAPPPA!':
        z.press(key)
    assert z.tx() == bytes([0xb0,10,100])
    z.press(' ')
    assert z.tx()[3:] == cleanup([0])


def midi_manual():
    z = Sam()
    select_sam(z)
    z.choose(Menu.MIDI_MANUAL)
    assert not z.tx() and 'C4 60' in z.screen()
    def press(keys):
        for k in keys:
            z.press(k)
    press('PAP!')
    assert z.tx() == bytes([0xc1,1]) and 'C1 01' in z.screen()
    press('A!P')
    assert z.tx()[-6:] == bytes.fromhex('91 3C 64 81 3C 00')
    assert 'C#4 61' in z.screen() and not z.val('midi_panel.playing')
    press('AP!QQQP')
    assert z.tx()[-6:] == bytes.fromhex('91 3D 65 81 3D 00')
    press('AAAAPAP!')
    assert z.tx()[-3:] == bytes.fromhex('B2 08 65')
    press('A!AOQP!')
    assert z.tx()[-6:] == bytes.fromhex('E2 00 40 E2 68 47')
    press('P'*10+'!')
    assert z.val('midi_panel.bend',2) == 16383 and z.tx()[-3:] == bytes([0xe2,127,127])
    press('O'*17+'!')
    assert z.val('midi_panel.bend',2) == 0 and z.tx()[-3:] == bytes([0xe2,0,0])
    press('AA!A!')
    assert z.tx().endswith(cleanup(range(16),[(2,61)]))
    assert 'EF 00 40' in z.screen() and not z.val('midi_panel.playing')
    z.press(' ')
    idle(z)
    z.out.clear()
    z.choose(Menu.PIANO)
    assert z.tx() == bytes([0xc2,1])
    z.frame('A')
    assert z.tx()[-3:] == bytes([0x92,60,101])
    z.press('A ')
    idle(z)
    assert z.tx().endswith(cleanup([2],[(2,60)]))
    z.choose(Menu.MIDI_MANUAL)
    # Adjust step survives a round trip through Piano. Exercise the
    # upper and lower stops of each field, including the two minima of 1.
    for _ in range(16):
        z.press('P')
    assert z.val('midi_panel.channel') == 16
    for _ in range(16):
        z.press('O')
    assert z.val('midi_panel.channel') == 1
    for field in ('program', 'note', 'velocity', 'controller', 'cc_value'):
        press('AP')
        assert z.val('midi_panel.'+field, 2) == 127
        z.press('O')
        assert z.val('midi_panel.'+field, 2) == (1 if field == 'velocity' else 0)
        if field == 'note':
            assert 'C-1 0' in z.screen()
    z.press(' ')
    idle(z)


def midi_piano():
    z = Sam()
    select_sam(z)
    z.choose(Menu.PIANO)
    z.out.clear()
    for _ in range(20):
        z.frame('ADG')
    assert z.tx() == bytes.fromhex('90 3C 64 90 40 64 90 43 64')
    assert z.mem[0x5800+15*32+5] == z.val('theme.current.cursor')
    z.frame('AG')
    assert z.tx()[-3:] == bytes([0x80,64,0])
    z.frame('AGP')
    assert z.tx().endswith(cleanup([0], [(0,60),(0,67)]))
    assert z.val('piano.base') == 72
    z.out.clear()
    z.frame('AG')
    z.frame()
    assert not z.tx()
    for i, key in enumerate('AWSEDFTGYHUJK'):
        z.press(key)
        assert z.tx()[-6:] == bytes([0x90,72+i,100,0x80,72+i,0])
    z.frame('WUK')
    z.frame('WUK!')
    assert z.tx().endswith(cleanup(range(16), [(0,73),(0,82),(0,84)]))
    z.out.clear()
    z.frame('WUK')
    z.frame()
    assert not z.tx()
    for _ in range(12):
        z.press('O')
    assert z.val('piano.base') == 12
    for _ in range(12):
        z.press('P')
    assert z.val('piano.base') == 108
    z.frame('K')
    z.press('^0')
    assert z.tx().endswith(cleanup([0],[(0,120)]))
    idle(z)


def midi_songs():
    # Play both files in full, decoding the bits actually sent via AY.
    # The disk case also exercises loading an arbitrary, mixed-case name.
    for disk, name, channels in ((False,'blues2',8), (True,'canyon',7)):
        z = Spectrum()
        if disk:
            z.mount(DISK.read_bytes())
            z.mem[z.labels['disk_mode']] = 1
            i = z.disk.index(b'CANYON  MID')
            z.disk[i:i+11] = b'Jazz    mId'
            z.choose(Root.THEME)
        z.choose(Root.MIDI)
        if disk:
            z.mem[z.labels['midi_io.track']] = 1
        z.out.clear()
        z.choose(Menu.MUSIC)
        assert ('Jazz.mId' if disk else 'Blues2') in z.screen()
        assert ('170' if disk else '132') in z.screen()
        data = (MUSIC/(name+'.mid')).read_bytes()
        events = list(midi_events(data))
        assert len({msg[0] & 15 for _,msg in events if msg and msg[0] >> 4 == 9}) == channels
        body = b''.join(msg for _, msg in events)
        start = z.r[25]
        finish(z)
        duration = (z.r[25]-start)/3546900
        assert abs(duration-events[-1][0]/1e6) < 0.3, duration
        assert z.val('smf.position',2) == len(data) > 16384
        assert 'End of track' in z.screen()
        assert uart(z) == RESET + body + cleanup(range(16))
        if disk:
            z.press('P')
            assert 'BLUES2.MID' in z.screen()
            z.press('O')
            assert 'Jazz.mId' in z.screen()
        z.press(' ')
        z.press(' ')
        assert z.mem[0x5b5c] == 16
        z.choose(Root.AY)
        z.choose(Menu.MUSIC)
        assert z.val('core.finished') == 0
        z.press(' ')
        z.press(' ')
        z.choose(Root.MIDI)
        z.choose(Menu.MUSIC)
        assert ('Jazz.mId' if disk else 'Blues2') in z.screen()


def smf(track, division=100, fmt=0):
    return struct.pack('>4sIHHH4sI', b'MThd',6,fmt,1,division,b'MTrk',len(track)) + track


def disk_song(data, board=Sam):
    z = board()
    z.mount(DISK.read_bytes())
    z.mem[z.labels['disk_mode']] = 1
    i = z.disk.index(b'BLUES2  MID')
    # Relocate the test file away from the rest of the disk.
    offset = len(z.disk)-32768
    z.disk[offset:offset+len(data)] = data
    struct.pack_into('<HBBB', z.disk, i+11, len(data), (len(data)+255)//256, 0, offset//4096)
    select_sam(z)
    return z


END = b'\x00\xff\x2f\x00'


def midi_shutdown_errors():
    # One busy interval lasts until the transport closes. An erroneous
    # automatic reopen would immediately send data (including System Reset).
    class BusyUntilClose(Sam):
        def write_port(self, r, port, value, offset):
            super().write_port(r, port, value, offset)
            if port == 0xa1cf and value == 0xff:
                self.busy = False

    def blocked(z):
        assert not z.busy and not z.tx()
        assert z.val('core.finished') == 2 and 'TX timeout' in z.screen()
        idle(z)
        z.out.clear()
        z.frame()
        z.press('P')
        assert not z.out and z.val('core.finished') == 2
        z.press('!')
        assert z.tx() and not z.val('core.finished')
        assert 'TX timeout' not in z.screen()

    for test, last in ((Menu.SOUND,31), (Menu.MIDI_CHANNEL,63)):
        z = BusyUntilClose()
        select_sam(z)
        z.option(1)
        z.choose(test)
        for _ in range(700):
            if z.val('scenario.index') == last and z.val('scenario.timer') == 1:
                break
            z.frame()
        else:
            raise AssertionError('Did not reach the final Note Off')
        z.out.clear()
        z.busy = True
        z.frame()
        blocked(z)

    # The delayed End of Track leaves one note held for stop() to release.
    # Exercise both automatic completion and a user-requested switch.
    for switch in ('', 'O', 'P'):
        z = disk_song(smf(bytes.fromhex('00 90 3C 40 14 FF 2F 00')), BusyUntilClose)
        z.option(1)
        z.choose(Menu.MUSIC)
        assert z.tx().endswith(bytes.fromhex('90 3C 40'))
        z.out.clear()
        z.busy = True
        if switch:
            z.press(switch)
        else:
            for _ in range(10):
                if z.val('core.finished'):
                    break
                z.frame()
        blocked(z)
        assert 'BLUES2.MID' in z.screen() and not z.val('midi_io.track')
        z.press('P')
        assert 'CANYON.MID' in z.screen()


def midi_events_test():
    # Two tempos, running status for one and two data bytes, channel
    # pressure, meta skip, split SysEx and an escaped real-time message.
    track = bytes.fromhex(
        '00 FF 03 04 44 45 4D 4F 00 C2 03 00 04 00 D2 7F 00 01 '
        '00 F0 03 7E 7F 09 00 F7 02 01 F7 00 F7 01 FA '
        '00 92 3C 78 00 40 02 00 A2 40 07 00 B2 40 7F 00 E2 00 40 '
        '64 82 40 00 00 FF 51 03 03 D0 90 81 48 92 3C 00') + END
    song = smf(track)
    z = disk_song(song)
    z.option(1)
    z.choose(Menu.MUSIC)
    start = z.r[25]
    assert 'DEMO' in z.screen()
    changed = False
    for _ in range(60):
        if z.val('core.finished'):
            break
        z.frame()
        if z.val('smf.tempo',3) == 250000:
            changed = '240' in z.screen()
    assert changed and z.val('core.finished') == 1
    assert abs((z.r[25]-start)/3546900 - 1) < 0.06
    expected = b''.join(msg for _, msg in midi_events(song))
    assert z.tx() == RESET + expected + cleanup(range(16))
    z.out.clear()
    z.frame()
    assert z.tx() == RESET and z.val('core.finished') == 0
    z.frame()
    z.frame()
    z.press('P')
    assert cleanup(range(16), [(2,60),(2,64)]) + RESET in z.tx()
    assert 'CANYON.MID' in z.screen()
    z.press(' ')
    idle(z)

    # The largest legal file ends in the final byte of bank 4. A long
    # unknown meta event uses a three-byte length and spans the page break.
    payload = 32768 - 22 - 6 - len(END) - 4
    full = smf(bytes.fromhex('00 FF 01') + bytes([0x81, 128 | (payload >> 7 & 127),
              payload & 127]) + bytes(payload) + bytes.fromhex('00 9F 7F 01') + END)
    assert len(full) == 32768
    path = BUILD/'Brass.MID'
    path.write_bytes(full)
    disk, names = add_tracks(DISK.read_bytes(), [path])
    assert names == ['BRASS.MID']
    z = Sam()
    z.mount(disk)
    z.mem[z.labels['disk_mode']] = 1
    select_sam(z)
    z.choose(Menu.MUSIC)
    z.out.clear()
    z.press('O')
    finish(z)
    assert z.val('smf.position',2) == 32768 and 'BRASS.MID' in z.screen()
    assert z.tx().endswith(RESET + bytes.fromhex('9F 7F 01') + cleanup(range(16), [(15,127)]))

    # Four-byte delta never wraps into an immediate note. A SysEx that
    # spans frames can still be stopped, closing it before the cleanup CCs.
    z = disk_song(smf(bytes.fromhex('FF FF FF 7F 90 01 02') + END, 32767))
    z.choose(Menu.MUSIC)
    for _ in range(10):
        z.frame()
    assert z.tx() == RESET and not z.val('core.finished')
    z.press(' ')
    z = disk_song(smf(bytes.fromhex('00 F0 81 01') + bytes(128) + b'\xf7' + END))
    z.choose(Menu.MUSIC)
    assert z.tx() == RESET + b'\xf0' + bytes(24)
    z.press(' ')
    assert z.tx().endswith(b'\xf7' + cleanup(range(16)))
    z.out.clear()
    z.choose(Menu.MUSIC)
    finish(z)
    assert z.tx() == RESET + b'\xf0' + bytes(128) + b'\xf7' + cleanup(range(16))


def midi_bad_files():
    invalid = [b'RIFF', smf(END,fmt=1), smf(END,fmt=2), smf(END,0), smf(END,0x8001),
               smf(END)[:-1], smf(END+END), smf(b''), smf(bytes.fromhex('00 90 60')),
               smf(bytes.fromhex('00 FF 03 81 00 41')), smf(bytes.fromhex('00 F0 7F')),
               smf(bytes.fromhex('00 FF 51 03 00 00 00') + END),
               smf(bytes.fromhex('FF FF FF FF 00') + END),
               smf(bytes.fromhex('00 11 22') + END),
               smf(bytes.fromhex('00 92 44 7F 00 92 01 FF') + END)]
    for data in invalid:
        try:
            classify(BUILD/'bad.mid',data)
        except ValueError:
            pass
        else:
            raise AssertionError(data)
        z = disk_song(data)
        z.option(1)
        z.choose(Menu.MUSIC)
        assert z.val('core.finished') == 2 and 'Invalid file' in z.screen(), data
        idle(z)
        z.press('P')
        assert 'CANYON.MID' in z.screen() and not z.val('core.finished')
        z.press(' ')
        idle(z)
    try:
        classify(BUILD/'big.mid', bytes(32769))
    except ValueError as exc:
        assert '32768' in str(exc)
    else:
        raise AssertionError('Oversize MIDI accepted')
