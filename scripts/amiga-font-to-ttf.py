#!/usr/bin/env python3
"""Converts an Amiga diskfont bitmap (a FONTS:<name>/<size> file) to a
TrueType font made of square pixels, so the glyphs stay pixel-exact at
whole multiples of their size. Latin-1 printable characters only.

    python3 -m venv /tmp/v && /tmp/v/bin/pip install fonttools
    /tmp/v/bin/python scripts/amiga-font-to-ttf.py FONTS/XEN/11 RO/Resources/Fonts/XEN.ttf XEN \\
        "© 1992-97 Martin Huttenloher. Used in RO with his permission."

Used for XEN/11 from MagicWB 2.1p (Aminet util/wb/MagicWB21p.lha).
"""
import struct
import sys

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

src, out, family, copyright = sys.argv[1:5]
b = open(src, "rb").read()
if struct.unpack(">I", b[:4])[0] != 0x3F3:
    sys.exit("not an Amiga hunk file")
# Hunk header: no resident names, then the hunk table.
_, first, last = struct.unpack(">III", b[8:20])
p = 20 + 4 * (last - first + 1)
if struct.unpack(">I", b[p:p + 4])[0] & 0x3FFFFFFF != 0x3E9:
    sys.exit("no code hunk")
size = struct.unpack(">I", b[p + 4:p + 8])[0] * 4
d = b[p + 8:p + 8 + size]  # pointers in the font are offsets into this hunk

# moveq #-1,d0; rts (4) + DiskFontHeader node/id/rev/segment/name (54) = TextFont.
tf = 58
ysize, _style, flags, xsize, baseline = struct.unpack(">HBBHH", d[tf + 20:tf + 28])
lo, hi = d[tf + 32], d[tf + 33]
chardata, modulo, charloc, charspace, charkern = struct.unpack(">IHIII", d[tf + 34:tf + 52])


def word(table, i):
    return struct.unpack(">h", d[table + 2 * i:table + 2 * i + 2])[0]


def bit(x, y):
    return d[chardata + y * modulo + x // 8] >> (7 - x % 8) & 1


PX = 100  # units per pixel; one em is the font's height
asc, desc = (baseline + 1) * PX, (ysize - baseline - 1) * PX
order, glyphs, cmap, hmtx = [".notdef"], {".notdef": TTGlyphPen(None).glyph()}, {}, {".notdef": (xsize * PX, 0)}
for i, c in enumerate(range(lo, hi + 1)):
    if c < 0x20 or 0x7F <= c < 0xA0:
        continue
    off, width = struct.unpack(">HH", d[charloc + 4 * i:charloc + 4 * i + 4])
    adv = word(charspace, i) if charspace else xsize
    kern = word(charkern, i) if charkern else 0
    pen = TTGlyphPen(None)
    left = None
    for y in range(ysize):
        x = 0
        while x < width:
            if not bit(off + x, y):
                x += 1
                continue
            s = x
            while x < width and bit(off + x, y):
                x += 1
            x0, x1 = (kern + s) * PX, (kern + x) * PX
            top, bottom = (baseline - y + 1) * PX, (baseline - y) * PX
            pen.moveTo((x0, bottom)); pen.lineTo((x0, top)); pen.lineTo((x1, top)); pen.lineTo((x1, bottom))
            pen.closePath()
            left = x0 if left is None else min(left, x0)
    name = f"uni{c:04X}"
    order.append(name)
    glyphs[name] = pen.glyph()
    cmap[c] = name
    hmtx[name] = (adv * PX, left or 0)

fb = FontBuilder(ysize * PX, isTTF=True)
fb.setupGlyphOrder(order)
fb.setupCharacterMap(cmap)
fb.setupGlyf(glyphs)
fb.setupHorizontalMetrics(hmtx)
fb.setupHorizontalHeader(ascent=asc, descent=-desc)
fb.setupNameTable({"familyName": family, "styleName": "Regular",
                   "psName": family.replace(" ", "") + "-Regular", "copyright": copyright})
fb.setupOS2(sTypoAscender=asc, sTypoDescender=-desc, sTypoLineGap=0, usWinAscent=asc, usWinDescent=desc)
fb.setupPost(isFixedPitch=int(not charspace or len({word(charspace, i) for i in range(hi - lo + 1)}) == 1))
fb.save(out)
print(f"{src}: {ysize} px high, {xsize} wide, baseline {baseline}, chars {lo}-{hi} -> {out}")
