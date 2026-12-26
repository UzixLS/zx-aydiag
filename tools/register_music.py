"""AYDiag register streams. One record per change of a 50 Hz frame.

AD1, device byte, 16 ASCII title bytes. Then (ticks, count, count pairs).
FF selects a bank. Zero-time initialization precedes timed frames, 00 00
ends the file. Preserve register order, even repeated writes to key-on.
"""
from pathlib import Path
import gzip
import io
import zlib
import struct
import sys

EXT = ('VGY', 'SIR', 'VG3')
MAX_WRITES = 36
MAX_INIT = 512
MAX_LENGTH = 32768


def legal(device, bank, reg):
    if device == 0:
        return (reg in (0x24, 0x25, 0x26, 0x27, 0x28)
                or 0x30 <= reg <= 0xb2 and reg % 4 != 3)
    if device == 1:
        return reg <= 0x18
    return (reg in ((4, 5) if bank else (1, 2, 3, 4, 8, 0xbd))
            or reg >> 5 in (1, 2, 3, 4, 7) and reg & 31 < 22 and reg & 7 < 6
            or 0xa0 <= reg <= 0xc8 and reg & 15 <= 8)


def validate(data):
    if (len(data) > MAX_LENGTH or len(data) < 24 or data[:3] != b'AD1'
            or data[3] >= len(EXT)):
        raise ValueError('Invalid AYDiag stream header or size')
    pos, device, bank, init, timed = 20, data[3], 0, 0, False
    while pos+2 <= len(data):
        ticks, count = data[pos:pos+2]
        pos += 2
        if not (ticks or count):
            if timed and pos == len(data):
                return EXT[device]
            break
        if ticks:
            timed = True
            if count > MAX_WRITES:
                raise ValueError('Too many writes in a 50 Hz frame')
        else:
            init += count
            if timed or init > MAX_INIT:
                raise ValueError('Invalid initialization block')
        if pos+2*count > len(data):
            break
        for _ in range(count):
            reg, value = data[pos:pos+2]
            pos += 2
            if reg == 255 and device != 1 and value < 2:
                bank = value
            elif not legal(device, bank, reg):
                raise ValueError(f'Invalid {EXT[device]} register {reg:02X}')
    raise ValueError('Truncated or malformed register stream')


class Stream:
    def __init__(self, device, title):
        self.data = bytearray(b'AD1'+bytes([device])+title.encode('ascii', 'replace')[:16].ljust(16))
        self.bank = 0
        self.initialized = 0

    def frame(self, ticks, events):
        pairs = bytearray()
        for bank, reg, value in events:
            if bank != self.bank:
                pairs.extend((255, bank))
                self.bank = bank
            pairs.extend((reg, value))
        if not ticks:
            self.initialized += len(pairs)//2
            if self.initialized > MAX_INIT:
                raise ValueError(f'Initialization exceeds {MAX_INIT} register pairs')
        elif len(pairs) > 2*MAX_WRITES:
            raise ValueError(f'Too dense at 50 Hz (limit {MAX_WRITES} writes per frame)')
        while ticks or pairs:
            count = min(len(pairs)//2, 255)
            self.data.extend((min(ticks, 255), count))
            self.data.extend(pairs[:count*2])
            del pairs[:count*2]
            ticks = max(0, ticks-255)
            if len(self.data)+2 > MAX_LENGTH:
                raise ValueError('Stream exceeds 32768 bytes, select a shorter --seconds interval')

    def finish(self):
        self.data.extend((0, 0))
        validate(self.data)
        return bytes(self.data)


def vgm(data, title, seconds=None):
    if data.startswith(b'\x1f\x8b'):
        with gzip.GzipFile(fileobj=io.BytesIO(data)) as f:
            data = f.read(16*1024*1024+1)
        if len(data) > 16*1024*1024:
            raise ValueError('VGZ expands beyond 16 MiB')
    if len(data) < 64 or data[:4] != b'Vgm ':
        raise ValueError('Missing VGM header')
    def word(offset):
        return struct.unpack_from('<I', data, offset)[0]
    end = word(4)+4 if word(4) else len(data)
    start = word(0x34) if word(8) >= 0x150 else 0
    pos = 0x34+start if start else 0x40
    if not 64 <= pos < end <= len(data):
        raise ValueError('Invalid VGM offsets')
    setup = []
    events = []
    output = None
    samples = previous = 0
    limit = seconds*44100 if seconds else None
    waits = {0x62:735, 0x63:882}

    def flush(ticks):
        if setup:
            output.frame(0, setup)
            setup.clear()
        output.frame(ticks, events)
        events.clear()

    while pos < end:
        op = data[pos]
        pos += 1
        if op == 0x66 or limit and samples >= limit:
            break
        if op in (0x55, 0xa5, 0x5e, 0x5f):
            if pos+2 > end:
                raise ValueError('Truncated VGM write')
            reg, value = data[pos:pos+2]
            pos += 2
            device = 0 if op in (0x55, 0xa5) else 2
            bank = int(op in (0xa5, 0x5f))
            if device == 0 and reg < 16:
                continue  # FM diagnostic never touches the SSG or its I/O pins.
            if not legal(device, bank, reg):
                raise ValueError(f'Unsupported VGM register {reg:02X}')
            if output is None:
                output = Stream(device, title)
            elif output.data[3] != device:
                raise ValueError('Mixed VGM chip families')
            # Only silent writes at sample zero qualify as initialization.
            # The first key-on or wait starts the normal frame budget.
            if device == 0:
                key_on = reg == 0x28 and value & 0xf0
            else:
                key_on = (0xb0 <= reg <= 0xb8 and value & 0x20
                          or reg == 0xbd and value & 0x20 and value & 0x1f)
            if samples == 0 and not events and not key_on:
                setup.append((bank, reg, value))
                if len(setup) > MAX_INIT:
                    raise ValueError('VGM initialization too large')
                continue
            frame = samples//882
            if frame != previous:
                flush(frame-previous)
                previous = frame
            events.append((bank, reg, value))
            if len(events) > MAX_WRITES:
                raise ValueError('VGM register burst too dense')
        elif op == 0x61 and pos+2 <= end:
            samples += int.from_bytes(data[pos:pos+2], 'little')
            pos += 2
        elif op in waits:
            samples += waits[op]
        elif 0x70 <= op <= 0x7f:
            samples += (op & 15)+1
        elif op == 0x64 and pos+3 <= end and data[pos] in waits:
            waits[data[pos]] = int.from_bytes(data[pos+1:pos+3], 'little')
            pos += 3
        else:
            raise ValueError(f'Unsupported or truncated VGM command {op:02X}')
    else:
        if not limit or samples < limit:
            raise ValueError('Missing VGM end command')
    if output is None:
        raise ValueError('No FM events in VGM')
    if limit:
        samples = min(samples, limit)
    flush(max(1, (samples+881)//882-previous))
    return output.finish()


def psid(data, title, seconds=15, subtune=None):
    if len(data) < 118 or data[:4] != b'PSID':
        raise ValueError('Expected single-chip PSID')
    version, offset, load, init, play, songs, default, speed = struct.unpack_from('>7HI', data, 4)
    track = default if subtune is None else subtune
    if (not 1 <= version <= 4 or not 1 <= track <= songs <= 256
            or not (118 if version == 1 else 124) <= offset < len(data)
            or not play or speed & (1 << min(31, track-1))):
        raise ValueError('Expected a PSID subtune with a VBlank play address')
    flags = int.from_bytes(data[118:120], 'big') if version >= 2 else 0
    if flags & 3 or version >= 3 and data[122] or version >= 4 and data[123]:
        raise ValueError('MUS, PlaySID-specific and multi-SID files are unsupported')
    if not load:
        load = int.from_bytes(data[offset:offset+2], 'little')
        offset += 2
    if offset >= len(data) or load+len(data)-offset > 65536:
        raise ValueError('Invalid PSID load address or size')
    try:
        from py65.devices.mpu6502 import MPU
    except ImportError:
        sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'.deps'))
        try:
            from py65.devices.mpu6502 import MPU
        except ImportError:
            raise ValueError('Install py65==1.2.0 to import PSID') from None

    events = []

    class Memory(bytearray):
        def __setitem__(self, addr, value):
            super().__setitem__(addr, value)
            if (isinstance(addr, int) and 0xd400 <= addr < 0xd800
                    and self[1] & 4 and self[1] & 3 and addr & 31 <= 24):
                events.append((0, addr & 31, value))

    mem = Memory(65536)
    mem[0:2] = bytes([0x2f,0x37])
    mem[load:load+len(data)-offset] = data[offset:]
    hz = 60 if flags & 12 == 8 else 50
    mem[0x2a6] = int(hz == 50)
    cpu = MPU(memory=mem)
    cpu.a = track-1

    def call(pc):
        cpu.pc = pc
        cpu.stPushWord(0xfffe)
        for _ in range(65536):
            if cpu.pc == 0xffff:
                return
            opcode = cpu.memory[cpu.pc]
            if opcode == 0:
                break
            if not cpu.cycletime[opcode]:
                raise ValueError(f'Unsupported PSID opcode {opcode:02X} at {cpu.pc:04X}')
            try:
                cpu.step()
            except IndexError as exc:
                raise ValueError('Invalid PSID memory access') from exc
        raise ValueError(f'PSID routine {pc:04X} failed to return')

    text = data[22:54].split(b'\0')[0].decode('ascii', 'replace').strip()
    out = Stream(1, text or title)
    call(init or load)
    out.frame(0, events)
    events.clear()
    pending = None
    last = 0
    for frame in range(seconds*50):
        for _ in range((frame+1)*hz//50-frame*hz//50):
            call(play)
        if events:
            if frame != last:
                out.frame(frame-last, pending or [])
            pending, events = events, []
            last = frame
    if pending is None:
        raise ValueError('No SID writes from PSID play routine')
    out.frame(seconds*50-last, pending)
    return out.finish()


def convert(path, data, seconds=None, subtune=None):
    if seconds is not None and not 1 <= seconds <= 3600:
        raise ValueError('--seconds must be 1..3600')
    ext = path.suffix.lower()
    if ext in ('.vgm', '.vgz'):
        try:
            return vgm(data, path.stem, seconds)
        except (EOFError, gzip.BadGzipFile, zlib.error) as exc:
            raise ValueError('Invalid VGZ') from exc
    if ext in ('.sid', '.psid'):
        return psid(data, path.stem, seconds or 15, subtune)
    return None
