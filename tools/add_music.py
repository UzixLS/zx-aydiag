"""Append tracks to a new AYDiag TRD without modifying the source image."""
import argparse
from pathlib import Path
import struct


def check_mod(data):
    """Subset mixed by the Spectrum CPU. Never rewrite the source module."""
    if data[1080:1084] not in (b'M.K.', b'M!K!', b'4CHN') or not 1 <= data[950] <= 128:
        raise ValueError('Expected a 4-channel MOD with 31 sample slots')
    patterns = max(data[952:1080]) + 1
    pcm = 1084 + 1024*patterns
    total = 0
    for i in range(31):
        size, tune, volume, start, loop = struct.unpack_from('>HBBHH', data, 42+30*i)
        if not size:
            continue
        if tune or volume > 64:
            raise ValueError(f'MOD sample {i+1} needs finetune 0 and volume 0..64')
        if loop > 1 and (loop < 4 or start+loop > size):
            raise ValueError(f'MOD sample {i+1} needs a valid loop of at least 8 bytes')
        total += 2*size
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


def classify(path, data):
    extension = path.suffix.lower()
    maximum = 32768 if extension in ('.wav', '.mod') else 16384
    if not 0 < len(data) <= maximum:
        raise ValueError(f'{path} must contain 1..{maximum} bytes')
    if extension in ('.pt3', '.02ts', '.ts') and len(data) > 201:
        if data.endswith(b'02TS'):
            a, n, b, m = struct.unpack_from('<4sH4sH', data, len(data)-16)
            if a != b'PT3!' or b != a or n+m+16 != len(data) or min(n,m) <= 201:
                raise ValueError(f'{path} has an invalid 02TS footer')
            return 'TS'
        if extension == '.pt3' and data[100] and data[101] > data[102]:
            return 'AY'
    elif extension in ('.saa', '.etc') and data[10:18] == b'ETracker':
        return 'SA'
    elif extension in ('.rtttl', '.rttl', '.txt') and len(data) < 16384:
        if data.isascii() and data.count(b':') == 2:
            return 'BP'
    elif extension == '.mod':
        check_mod(data)
        return 'MD'
    elif extension == '.ad4' and len(data) == 3072 and data[192:196] == b'AD4\x01':
        return 'MX'
    elif extension == '.wav':
        if (len(data)>44 and data[:4] == b'RIFF'
                and struct.unpack_from('<I',data,40)[0] == len(data)-44):
            for ch, prefix in ((1,'CV'), (2,'ST'), (4,'SD')):
                for hz in (4000,8000):
                    fmt = struct.pack('<IHHIIHH',16,1,ch,hz,hz*ch,ch,8)
                    if data[8:40] == b'WAVEfmt '+fmt+b'data' and len(data)%ch == 0:
                        return prefix
        raise ValueError(f'{path} needs a 44-byte WAV header and 8-bit PCM, 1/2/4 channels at 4000 or 8000 Hz')
    raise ValueError(f'Unsupported track or invalid header in {path}')


def add_tracks(image, tracks):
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
        prefix = classify(path, data)
        sectors = (len(data)+255)//256
        if sectors > free or count >= 128 or disk[count*16]:
            raise ValueError('Not enough free space or no free directory entry')
        name = next(f'{prefix}{i:<6}C'.encode() for i in range(1,130)
                    if f'{prefix}{i:<6}C'.encode() not in names)
        names.add(name)
        struct.pack_into('<9sHHBBB', disk, count*16, name, 0xc000, len(data),
                         sectors, first%16, first//16)
        disk[first*256:(first+sectors)*256] = data.ljust(sectors*256, bytes(1))
        first += sectors
        free -= sectors
        count += 1
        added.append(name[:8].decode().rstrip()+'.C')
    struct.pack_into('<BBBBH', disk, 0x8e1, first%16, first//16, geometry, count, free)
    return disk, added


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('tracks', type=Path, nargs='+')
    args = parser.parse_args()
    try:
        disk, names = add_tracks(args.source.read_bytes(), args.tracks)
        with args.output.open('xb') as dest:
            dest.write(disk)
        for path, name in zip(args.tracks, names):
            print(f'{name}   {path}')
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
