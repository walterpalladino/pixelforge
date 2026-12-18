#!/usr/bin/env python3
"""Turns a SuperCard Pro flux image (.scp) of an Amiga double-density disk into an
.adf (80 cylinders x 2 heads x 11 sectors x 512 bytes), for emulators that read
no .scp (FS-UAE). Used by the Amiga emulator check (docs/EMULATOR_CHECKS.md).

Each track's flux is turned into MFM bits (2 us cells, following the drive's
speed), every sector found after its 0x4489 0x4489 sync is decoded and checked
against its header and data checksums. The revolutions are decoded as one
stream, so a sector damaged in one is taken from another. A disk with sectors no revolution gives (copy protection,
damage) is reported, and the .adf is written only with --force (missing sectors
left as zeros).

Usage: tools/scp_to_adf.py disk.scp [out.adf] [--force]
"""

import struct
import sys

CYLINDERS = 80
HEADS = 2
SECTORS = 11
SECTOR_SIZE = 512
SYNC = "0100010010001001" * 2  # 0x4489 0x4489
MASK = 0x55555555


def read_header(data):
    if data[:3] != b"SCP":
        raise ValueError("not an SCP file")
    revolutions = data[5]
    resolution_ns = 25 * (data[0x0B] + 1)
    if data[0x09] != 0:
        raise ValueError("only 16-bit flux cells are supported")
    offsets = struct.unpack_from("<168I", data, 0x10)
    return revolutions, resolution_ns, offsets


def revolutions_of(data, offset, revolutions):
    """Each revolution's flux intervals, in ticks."""
    if data[offset:offset + 3] != b"TRK":
        raise ValueError("bad track header at %d" % offset)
    found = []
    for rev in range(revolutions):
        _duration, length, start = struct.unpack_from("<III", data, offset + 4 + rev * 12)
        cells = struct.unpack_from(">%dH" % length, data, offset + start)
        intervals = []
        carry = 0
        for cell in cells:
            if cell == 0:
                carry += 65536
                continue
            intervals.append(carry + cell)
            carry = 0
        found.append(intervals)
    return found


def bits_of(intervals, cell_ticks):
    """MFM bits from flux intervals: each interval is 2, 3 or 4 cells (a 1 after 1-3 0s)."""
    out = []
    cell = float(cell_ticks)
    for ticks in intervals:
        count = int(ticks / cell + 0.5)
        if count < 1:
            count = 1
        elif count > 5:
            count = 5
        # Follow the drive's speed slowly.
        cell += (ticks / count - cell) * 0.02
        out.append("0" * (count - 1) + "1")
    return "".join(out)


def long_at(bits, at):
    return int(bits[at:at + 32], 2)


def decode(odd, even):
    return ((odd & MASK) << 1) | (even & MASK)


def sectors_of(bits):
    """{sector: (track, 512 bytes)} of the sectors whose checksums match."""
    found = {}
    at = bits.find(SYNC)
    while at >= 0:
        start = at + len(SYNC)
        if start + (2 + 8 + 2 + 2 + 256) * 32 > len(bits):
            break
        raw = [long_at(bits, start + i * 32) for i in range(2 + 8 + 2 + 2 + 256)]
        info = decode(raw[0], raw[1])
        track = info >> 16 & 0xFF
        sector = info >> 8 & 0xFF
        header_sum = 0
        for value in raw[0:10]:
            header_sum ^= value
        data_sum = 0
        for value in raw[14:270]:
            data_sum ^= value
        if (info >> 24) == 0xFF and sector < SECTORS \
                and header_sum & MASK == decode(raw[10], raw[11]) \
                and data_sum & MASK == decode(raw[12], raw[13]):
            payload = bytearray()
            for i in range(128):
                payload += struct.pack(">I", decode(raw[14 + i], raw[14 + 128 + i]))
            found.setdefault(sector, (track, bytes(payload)))
        at = bits.find(SYNC, start)
    return found


def convert(path, force=False):
    data = open(path, "rb").read()
    revolutions, resolution_ns, offsets = read_header(data)
    cell_ticks = 2000 / resolution_ns  # DD: 2 us cells
    disk = bytearray(CYLINDERS * HEADS * SECTORS * SECTOR_SIZE)
    missing = []
    for track in range(CYLINDERS * HEADS):
        found = {}
        if offsets[track]:
            # The revolutions follow each other: decoded together, the sector that
            # crosses the index (cut in every single revolution) comes out whole.
            joined = []
            for intervals in revolutions_of(data, offsets[track], revolutions):
                joined.extend(intervals)
            for sector, (number, payload) in sectors_of(bits_of(joined, cell_ticks)).items():
                if number == track:
                    found.setdefault(sector, payload)
        for sector in range(SECTORS):
            if sector in found:
                at = (track * SECTORS + sector) * SECTOR_SIZE
                disk[at:at + SECTOR_SIZE] = found[sector]
            else:
                missing.append((track, sector))
    return bytes(disk), missing


def main(argv):
    force = "--force" in argv
    args = [a for a in argv if a != "--force"]
    if not args:
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2
    source = args[0]
    target = args[1] if len(args) > 1 else source.rsplit(".", 1)[0] + ".adf"
    disk, missing = convert(source, force)
    if missing:
        tracks = sorted({track for track, _ in missing})
        print("%s: %d sectors missing, on tracks %s" % (source, len(missing), tracks), file=sys.stderr)
        if not force:
            return 1
    with open(target, "wb") as out:
        out.write(disk)
    print("%s: %d sectors decoded -> %s" % (source, CYLINDERS * HEADS * SECTORS - len(missing), target))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
