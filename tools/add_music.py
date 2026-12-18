"""Append tracks to a new AYDiag TRD without modifying the source image."""
import argparse
from pathlib import Path
import struct


def classify(path, data):
    extension = path.suffix.lower()
    maximum = 255*256 if extension == '.wav' else 16384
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
