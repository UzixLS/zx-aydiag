"""Append tracks to a new AYDiag TRD without modifying the source image."""
import argparse
from pathlib import Path
import struct
if __package__:
    from . import register_music
else:
    import register_music


def check_mod(data, *, gs=False):
    """Validate a native GS module or the stricter Spectrum mixer subset."""
    if data[1080:1084] not in (b'M.K.', b'M!K!', b'4CHN') or not 1 <= data[950] <= 128:
        raise ValueError('Expected a 4-channel MOD with 31 sample slots')
    patterns = max(data[952:1080]) + 1
    pcm = 1084 + 1024*patterns
    total = 0
    for i in range(31):
        size, tune, volume, start, loop = struct.unpack_from('>HBBHH', data, 42+30*i)
        if not size:
            continue
        if gs:
            if tune > 15 or volume > 64 or (loop > 1 and start+loop > size):
                raise ValueError(f'Invalid GS MOD sample {i+1}')
            total += 2*size
            continue
        if tune or volume > 64:
            raise ValueError(f'MOD sample {i+1} needs finetune 0 and volume 0..64')
        if loop > 1 and (loop < 4 or start+loop > size):
            raise ValueError(f'MOD sample {i+1} needs a valid loop of at least 8 bytes')
        total += 2*size
    if gs:
        if not total or pcm+total != len(data):
            raise ValueError('GS MOD sample and pattern lengths disagree with file size')
        return
    if not 0 < total <= 9728 or pcm+total != len(data):
        raise ValueError('MOD size mismatch or sample data outside 1..9728 bytes')
    for p in set(data[952:952+data[950]]):
        for i in range(256):
            offset = 1084 + 1024*p + 4*i
            a, b, c, param = data[offset:offset+4]
            period = (a & 15)*256+b
            effect = c & 15
            where = f'MOD pattern {p}, row {i//4}, channel {i%4+1}'
            if a & 0xe0 or (period and not 113 <= period <= 856):
                raise ValueError(f'{where} has an invalid instrument or period')
            if not ((effect in (0, 13) and param == 0) or effect == 11
                    or (effect == 12 and param <= 64) or (effect == 15 and 1 <= param <= 31)):
                raise ValueError(f'{where} uses unsupported effect {effect:X}{param:02X}')


def midi_events(data):
    """Validate a Type 0 SMF and yield (time in microseconds, wire message).

    Keep time as an integer numerator until the final division. The empty
    message is End of Track, which may have its own nonzero delta.
    """
    if len(data) < 22 or data[:12] != b'MThd\0\0\0\6\0\0\0\1':
        raise ValueError('Expected an SMF type 0 MIDI file with one track')
    ppqn, tag, length = struct.unpack_from('>H4sI', data, 12)
    if not 0 < ppqn < 32768 or tag != b'MTrk' or length != len(data)-22:
        raise ValueError('Expected PPQN timing and one complete MIDI track')
    pos = 22

    def take(size):
        nonlocal pos
        start = pos
        pos += size
        if pos > len(data):
            raise ValueError('Truncated MIDI event')
        return data[start:pos]

    def vlq():
        value = 0
        for _ in range(4):
            byte = take(1)[0]
            value = (value << 7) | (byte & 127)
            if byte < 128:
                return value
        raise ValueError('MIDI variable-length quantity exceeds four bytes')

    status = ticks_us = 0
    tempo = 500000
    exclusive = False
    while True:
        ticks_us += vlq() * tempo
        first = take(1)[0]
        if first >= 128:
            status = first
        elif not status:
            raise ValueError('MIDI data without running status')
        else:
            pos -= 1
        if status == 0xff:
            kind = take(1)[0]
            payload = take(vlq())
            if kind >= 128:
                raise ValueError('Invalid MIDI meta event')
            if kind == 0x2f:
                if payload or pos != len(data) or exclusive:
                    raise ValueError('Invalid MIDI end of track')
                yield ticks_us // ppqn, b''
                return
            if kind == 0x51:
                if len(payload) != 3 or not any(payload):
                    raise ValueError('Invalid MIDI tempo')
                tempo = int.from_bytes(payload, 'big')
            status = 0
            continue
        if status in (0xf0, 0xf7):
            if status == 0xf0 and exclusive:
                raise ValueError('Nested MIDI SysEx')
            payload = take(vlq())
            message = (b'\xf0' if status == 0xf0 else b'') + payload
            exclusive = (exclusive or status == 0xf0) and 0xf7 not in payload
            status = 0
        else:
            if status >= 0xf0 or exclusive:
                raise ValueError('Invalid MIDI channel event')
            payload = take(1 if status >> 4 in (12, 13) else 2)
            if any(value > 127 for value in payload):
                raise ValueError('Invalid MIDI data byte')
            message = bytes([status]) + payload
        yield ticks_us // ppqn, message


def classify(path, data, *, gs_mod=False):
    extension = path.suffix.lower()
    if extension[1:].upper() in register_music.EXT:
        kind = register_music.validate(data)
        if extension[1:].upper() != kind:
            raise ValueError('Stream type and extension disagree')
        return kind
    maximum = 32768 if extension in ('.wav', '.mod', '.mid') else 16384
    if not 0 < len(data) <= maximum:
        raise ValueError(f'{path} must contain 1..{maximum} bytes')
    if extension in ('.pt3', '.02ts', '.ts') and len(data) > 201:
        if data.endswith(b'02TS'):
            a, n, b, m = struct.unpack_from('<4sH4sH', data, len(data)-16)
            if a != b'PT3!' or b != a or n+m+16 != len(data) or min(n,m) <= 201:
                raise ValueError(f'{path} has an invalid 02TS footer')
            return 'TS'
        if extension == '.pt3' and data[100] and data[101] > data[102]:
            return 'PT3'
    elif extension in ('.saa', '.etc') and data[10:18] == b'ETracker':
        return 'ETC'
    elif extension in ('.rtttl', '.rttl', '.rtt', '.txt') and len(data) < 16384:
        # The player skips the title before parsing ASCII settings and notes.
        title, _, score = data.partition(b':')
        if b'\0' not in title and score.isascii() and score.count(b':') == 1:
            return 'RTT'
    elif extension == '.mid':
        for _ in midi_events(data):
            pass
        return 'MID'
    elif extension == '.mod':
        check_mod(data, gs=gs_mod)
        return 'MOD'
    elif extension == '.wav':
        if (len(data)>44 and data[:4] == b'RIFF'
                and struct.unpack_from('<I',data,40)[0] == len(data)-44):
            for ch in (1,2,4):
                for hz in (4000,8000):
                    fmt = struct.pack('<IHHIIHH',16,1,ch,hz,hz*ch,ch,8)
                    if data[8:40] == b'WAVEfmt '+fmt+b'data' and len(data)%ch == 0:
                        return 'WAV'
        raise ValueError(f'{path} needs a 44-byte WAV header and 8-bit PCM, 1/2/4 channels at 4000 or 8000 Hz')
    raise ValueError(f'Unsupported track or invalid header in {path}')


def track_name(stem, extension, names):
    """Reserve a unique 8+1 CAT name while writing a full 8+3 entry."""
    stem = ''.join(c if ' ' <= c <= '~' and c != '.' else '_'
                   for c in stem.strip()).upper() or 'TRACK'
    for number in range(1,129):
        suffix = '' if number == 1 else f'-{number}'
        base = stem[:8-len(suffix)].rstrip() + suffix
        entry = f'{base:<8}{extension:<3}'.encode('ascii')
        if entry[:9] not in names:
            names.add(entry[:9])
            return entry, f'{base}.{extension}'
    raise ValueError('No free track name')


def add_tracks(image, tracks, *, seconds=None, subtune=None, gs_mod=False):
    disk = bytearray(image)
    if len(disk) != 655360 or disk[:9] != b'boot    B' or disk[0x8e7] != 16:
        raise ValueError('Expected an AYDiag 640K TRD')
    sector, track, geometry, count, free = struct.unpack_from('<BBBBH', disk, 0x8e1)
    first = track*16 + sector
    if first < 16 or first + free != len(disk)//256 or geometry != 0x16:
        raise ValueError('Invalid disk allocation information')
    names = {bytes(disk[i:i+9]).upper() for i in range(0,2048,16)}
    added = []
    for path in tracks:
        data = path.read_bytes()
        converted = register_music.convert(path, data, seconds, subtune)
        if converted is not None:
            data = converted
            extension = register_music.validate(data)
        else:
            extension = classify(path, data, gs_mod=gs_mod)
        sectors = (len(data)+255)//256
        if sectors > free or count >= 128 or disk[count*16]:
            raise ValueError('Not enough free space or no free directory entry')
        entry, name = track_name(path.stem, extension, names)
        struct.pack_into('<11sHBBB', disk, count*16, entry, len(data),
                         sectors, first%16, first//16)
        disk[first*256:(first+sectors)*256] = data.ljust(sectors*256, bytes(1))
        first += sectors
        free -= sectors
        count += 1
        added.append(name)
    struct.pack_into('<BBBBH', disk, 0x8e1, first%16, first//16, geometry, count, free)
    return disk, added


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('tracks', type=Path, nargs='+')
    parser.add_argument('--gs-mod', action='store_true', help='Allow MOD features outside the DAC mixer subset for native GS playback')
    parser.add_argument('--seconds', type=int, help='VGM/PSID excerpt length (whole VGM or 15 s PSID by default)')
    parser.add_argument('--subtune', type=int, help='PSID song number, starting at 1')
    args = parser.parse_args()
    try:
        disk, names = add_tracks(args.source.read_bytes(), args.tracks, seconds=args.seconds,
                                 subtune=args.subtune, gs_mod=args.gs_mod)
        with args.output.open('xb') as dest:
            dest.write(disk)
        for path, name in zip(args.tracks, names):
            print(f'{name}   {path}')
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
