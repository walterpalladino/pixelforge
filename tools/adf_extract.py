#!/usr/bin/env python3
"""Lists or extracts the files of an Amiga floppy image (.adf, OFS or FFS), for
the Amiga emulator check (docs/EMULATOR_CHECKS.md): the check boots a folder
holding a copy of the Deluxe Paint disk with a startup-sequence of its own.

Usage:
  tools/adf_extract.py disk.adf                 list every file with its size
  tools/adf_extract.py disk.adf --cat PATH      print one file (e.g. s/startup-sequence)
  tools/adf_extract.py disk.adf --to FOLDER     extract every file into FOLDER
"""

import os
import struct
import sys

BLOCK = 512
ROOT = 880
TYPE_DIR = 2


class Disk:
    def __init__(self, data):
        if data[:3] != b"DOS":
            raise ValueError("not an AmigaDOS disk")
        self.data = data
        self.ffs = data[3] & 1 == 1

    def block(self, number):
        return self.data[number * BLOCK:(number + 1) * BLOCK]

    @staticmethod
    def long(block, index):
        """Long `index` of a block, counted from its end when negative."""
        at = index * 4 if index >= 0 else BLOCK + index * 4
        return struct.unpack_from(">i", block, at)[0]

    @staticmethod
    def name(block):
        length = block[BLOCK - 80]
        return block[BLOCK - 79:BLOCK - 79 + length].decode("latin-1")

    def entries(self, directory):
        """(name, header block, is a directory) of a directory's entries."""
        found = []
        table = self.block(directory)
        for slot in range(72):
            header = self.long(table, 6 + slot)
            while header:
                entry = self.block(header)
                found.append((self.name(entry), header, self.long(entry, -1) == TYPE_DIR))
                header = self.long(entry, -4)  # next in the hash chain
        return sorted(found)

    def read(self, header):
        block = self.block(header)
        size = self.long(block, -47)
        out = bytearray()
        while True:
            # The data block table runs backwards from the end of the table.
            for slot in range(71, -1, -1):
                number = self.long(block, 6 + slot)
                if number == 0:
                    continue
                data = self.block(number)
                if self.ffs:
                    out += data
                else:
                    out += data[24:24 + self.long(data, 3)]
            extension = self.long(block, -2)
            if not extension:
                break
            block = self.block(extension)
        return bytes(out[:size])

    def walk(self, directory=ROOT, path=""):
        """(path, header, is a directory) of every entry below `directory`."""
        for name, header, is_dir in self.entries(directory):
            yield path + name, header, is_dir
            if is_dir:
                yield from self.walk(header, path + name + "/")

    def find(self, path):
        directory = ROOT
        parts = path.split("/")
        for depth, part in enumerate(parts):
            match = [e for e in self.entries(directory) if e[0].lower() == part.lower()]
            if not match:
                raise FileNotFoundError(path)
            if depth == len(parts) - 1:
                return match[0][1]
            directory = match[0][1]


def main(argv):
    if not argv:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    disk = Disk(open(argv[0], "rb").read())
    if len(argv) >= 3 and argv[1] == "--cat":
        sys.stdout.write(disk.read(disk.find(argv[2])).decode("latin-1"))
        return 0
    if len(argv) >= 3 and argv[1] == "--to":
        target = argv[2]
        for path, header, is_dir in disk.walk():
            where = os.path.join(target, *path.split("/"))
            if is_dir:
                os.makedirs(where, exist_ok=True)
            else:
                os.makedirs(os.path.dirname(where), exist_ok=True)
                with open(where, "wb") as out:
                    out.write(disk.read(header))
        return 0
    print("Volume %s (%s)" % (disk.name(disk.block(ROOT)), "FFS" if disk.ffs else "OFS"))
    for path, header, is_dir in disk.walk():
        print(path + "/" if is_dir else "%s %d" % (path, disk.long(disk.block(header), -47)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
