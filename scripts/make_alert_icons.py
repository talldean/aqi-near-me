# Makes the alert icons: a solid disc in the category's official EPA color on
# black (notification icons are drawn without transparency, on a black
# screen). Garmin draws the alert text itself, always white, so the icon is
# the one part of an alert we can color. Pure Python, no packages.
# Usage: python3 scripts/make_alert_icons.py resources/drawables [size]
import sys, struct, zlib
outdir = sys.argv[1]
S = int(sys.argv[2]) if len(sys.argv) > 2 else 60
SS = 4                      # supersampling, for smooth edges
R = S / 2 - 1               # disc radius, a pixel of margin


def png(rows, path):
    raw = b''.join(b'\x00' + bytes(r) for r in rows)
    ch = lambda t, c: struct.pack('>I', len(c)) + t + c + struct.pack('>I', zlib.crc32(t + c) & 0xffffffff)
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n'
                           + ch(b'IHDR', struct.pack('>IIBBBBB', S, S, 8, 6, 0, 0, 0))
                           + ch(b'IDAT', zlib.compress(raw, 9)) + ch(b'IEND', b''))


# coverage of each pixel by the disc, 0..1
cov = []
c = S / 2
for y in range(S):
    row = []
    for x in range(S):
        n = 0
        for sy in range(SS):
            for sx in range(SS):
                px = x + (sx + 0.5) / SS
                py = y + (sy + 0.5) / SS
                if (px - c) ** 2 + (py - c) ** 2 <= R * R:
                    n += 1
        row.append(n / (SS * SS))
    cov.append(row)

for name, hexc in [('alert_good', '00E400'), ('alert_moderate', 'FFFF00'),
                   ('alert_sensitive', 'FF7E00'), ('alert_unhealthy', 'FF0000'),
                   ('alert_very_unhealthy', '8F3F97'), ('alert_hazardous', '7E0023')]:
    col = bytes.fromhex(hexc)
    rows = []
    for y in range(S):
        r = bytearray()
        for x in range(S):
            a = cov[y][x]
            r += bytes(round(v * a) for v in col) + b'\xff'   # blended onto black, opaque
        rows.append(r)
    png(rows, f'{outdir}/{name}.png')
print('made', S, 'px icons in', outdir)
