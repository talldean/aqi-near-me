#!/usr/bin/env python3
# Store icons for the Connect IQ store: the launcher icon's design at
# 500 x 500 (store icon) or 128 x 128 (optional on-device icon).
# A ring of the six official EPA AQI colors (Good at the top, clockwise to
# Hazardous) around a Good-green center, on a solid navy background (Garmin's
# brand guidelines: sRGB, ~10 px padding, no black or transparent background,
# no text, no Garmin branding).
#
#   python3 scripts/make_store_icon.py store/icon-500.png
#   python3 scripts/make_store_icon.py store/icon-128.png 128
#
# Pure Python (no Pillow): 4x4 supersampling for smooth edges.
import math, struct, sys, zlib

SIZE = int(sys.argv[2]) if len(sys.argv) > 2 else 500
BG = (0x1C, 0x24, 0x33)                      # solid navy
AQI = [(0x00, 0xE4, 0x00), (0xFF, 0xFF, 0x00), (0xFF, 0x7E, 0x00),
       (0xFF, 0x00, 0x00), (0x8F, 0x3F, 0x97), (0x7E, 0x00, 0x23)]
C = SIZE / 2
# ring and center dot radii, scaled from the 500 px design (215, 150, 108)
R_OUT, R_IN, R_DOT = (SIZE * k / 500 for k in (215, 150, 108))
GAP = math.radians(3.0)                      # gap between ring segments
SS = 4                                       # supersamples per axis


def color_at(x, y):
    dx, dy = x - C, y - C
    r = math.hypot(dx, dy)
    if r <= R_DOT:
        return AQI[0]
    if R_IN <= r <= R_OUT:
        a = math.atan2(dx, -dy) % (2 * math.pi)   # 0 at the top, clockwise
        seg = int(a // (math.pi / 3))
        off = a - seg * math.pi / 3
        if GAP / 2 <= off <= math.pi / 3 - GAP / 2:
            return AQI[seg]
    return BG


def main(out):
    rows = []
    for py in range(SIZE):
        row = bytearray([0])
        for px in range(SIZE):
            s = [0, 0, 0]
            for j in range(SS):
                for i in range(SS):
                    c = color_at(px + (i + 0.5) / SS, py + (j + 0.5) / SS)
                    s[0] += c[0]; s[1] += c[1]; s[2] += c[2]
            n = SS * SS
            row += bytes((round(s[0] / n), round(s[1] / n), round(s[2] / n)))
        rows.append(bytes(row))

    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)

    png = (b'\x89PNG\r\n\x1a\n'
           + chunk(b'IHDR', struct.pack('>IIBBBBB', SIZE, SIZE, 8, 2, 0, 0, 0))
           + chunk(b'sRGB', b'\x00')
           + chunk(b'IDAT', zlib.compress(b''.join(rows), 9))
           + chunk(b'IEND', b''))
    with open(out, 'wb') as f:
        f.write(png)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'store/icon-500.png')
