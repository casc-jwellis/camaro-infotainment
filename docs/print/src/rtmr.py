import sys
out = sys.argv[1]

# geometry (SVG units ~ px)
COLX = {'D': 330, 'C': 398, 'B': 466, 'A': 586, 'AA': 654}
ROW0, RP = 88, 52
HW, HH = 62, 44
def ry(r): return ROW0 + (r - 1) * RP

relays = [  # name, colour, dash, rows, coil86, coil85, fuses, later
    ('R1', 'Powertrain', '#c62828', '', ('86', 'F13 +12V'), ('85', 'ECM X1-59'), [1, 2, 3, 4], False),
    ('R2', 'Key-on',     '#ef6c00', '8 4', ('86', 'IGN switch'), ('85', 'Ground'), [5, 6, 7], False),
    ('R3', 'Fuel pump',  '#1565c0', '2 3', ('86', 'ECM X1-50'), ('85', 'Ground'), [8], False),
    ('R4', 'Starter',    '#2e7d32', '10 3 2 3', ('86', 'START btn'), ('85', 'Ground'), [9], False),
    ('R5', 'A/C (later)', '#6a1b9a', '1 3', ('86', 'F13 +12V'), ('85', 'ECM X1-63'), [10], True),
]
fuses = {1: ('20 A', 'Inj/coils 1357'), 2: ('20 A', 'Inj/coils 2468'), 3: ('15 A', 'ECM X1-47'),
         4: ('10 A', 'O2 heaters'), 5: ('15 A', 'X1-19 + X1-18'), 6: ('20 A', '6L80 ignition'),
         7: ('7.5 A', 'MAF'), 8: ('20 A', 'Fuel pump'), 9: ('30 A', 'Starter "S"'), 10: ('10 A', 'A/C clutch')}

s = []
W, H = 1000, 712
s.append(f'<svg viewBox="0 0 {W} {H}" xmlns="http://www.w3.org/2000/svg" font-family="Inter, DejaVu Sans, sans-serif">')
# box outline
bx0, bx1, by0, by1 = 284, 702, 40, ry(10) + 40
s.append(f'<rect x="{bx0}" y="{by0}" width="{bx1-bx0}" height="{by1-by0+34}" rx="14" fill="#f4f4f4" stroke="#000" stroke-width="2.5"/>')
for c, x in COLX.items():
    s.append(f'<text x="{x}" y="{by0+22}" text-anchor="middle" font-size="15" font-weight="800">{c}</text>')
for r in range(1, 11):
    s.append(f'<text x="{(COLX["B"]+COLX["A"])/2}" y="{ry(r)+5}" text-anchor="middle" font-size="15" font-weight="800">{r}</text>')
s.append(f'<text x="{(bx0+bx1)/2}" y="{by1+24}" text-anchor="middle" font-size="13" font-weight="700">15305-4</text>')

# relay group bands
for i, (rn, rname, col, dash, c86, c85, fl, later) in enumerate(relays):
    y0 = ry(2 * i + 1) - HH / 2 - 3
    s.append(f'<rect x="{COLX["D"]-HW/2-5}" y="{y0}" width="{COLX["B"]-COLX["D"]+HW+10}" height="{RP+HH+6}" rx="7" fill="none" stroke="{col}" stroke-width="2" stroke-dasharray="{"5 4" if later else ""}"/>')

def hole(c, r, top, bot, fill='#fff', stroke='#000', dashed=False, plug=False):
    x, y = COLX[c], ry(r)
    da = ' stroke-dasharray="4 3"' if dashed else ''
    if plug:
        s.append(f'<rect x="{x-HW/2}" y="{y-HH/2}" width="{HW}" height="{HH}" rx="6" fill="#bbb" stroke="#555"{da}/>')
        s.append(f'<text x="{x}" y="{y+4}" text-anchor="middle" font-size="10" fill="#222" font-weight="700">{top}</text>')
        if bot:
            s.append(f'<text x="{x}" y="{y+16}" text-anchor="middle" font-size="8.5" fill="#222">{bot}</text>')
        return
    s.append(f'<rect x="{x-HW/2}" y="{y-HH/2}" width="{HW}" height="{HH}" rx="6" fill="{fill}" stroke="{stroke}" stroke-width="1.6"{da}/>')
    s.append(f'<text x="{x}" y="{y-4}" text-anchor="middle" font-size="13" font-weight="800">{top}</text>')
    s.append(f'<text x="{x}" y="{y+11}" text-anchor="middle" font-size="9.2">{bot}</text>')

# relay cavities
for i, (rn, rname, col, dash, c86, c85, fl, later) in enumerate(relays):
    r1, r2 = 2 * i + 1, 2 * i + 2
    hole('B', r1, '30', 'BATT feed', dashed=later)
    hole('C', r1, 'plug', '(no pin)', plug=True)
    hole('D', r1, c86[0], c86[1], dashed=later)
    hole('B', r2, c85[0], c85[1], dashed=later)
    hole('C', r2, '87a', 'plug', plug=True)
    f = fl
    hole('D', r2, '87', f'to F{f[0]}' + (f'–F{f[-1]}' if len(f) > 1 else ''), fill='#fff', stroke=col, dashed=later)
# fuse cavities
for r in range(1, 11):
    rel = next(x for x in relays if r in x[6])
    later = rel[7]
    hole('AA', r, 'IN', f'from {rel[0]} 87', stroke=rel[2], dashed=later)
    hole('A', r, 'OUT', fuses[r][1], dashed=later)

# jumper routing: left lanes, bottom lanes, right lanes
ybot0 = by1 + 52
for i, (rn, rname, col, dash, c86, c85, fl, later) in enumerate(relays):
    xl = 266 - i * 14
    xr = 722 + i * 14
    yb = ybot0 + i * 14
    yd = ry(2 * i + 2)
    da = f' stroke-dasharray="{dash}"' if dash else ''
    pts = [(COLX['D'] - HW / 2, yd), (xl, yd), (xl, yb), (xr, yb)]
    path = 'M' + ' L'.join(f'{x},{y}' for x, y in pts)
    ytop = min(ry(f) for f in fl)
    path += f' L{xr},{ytop}'
    s.append(f'<path d="{path}" fill="none" stroke="{col}" stroke-width="3"{da} stroke-linejoin="round"/>')
    s.append(f'<path d="M{xr},{yb} L{xr},{ytop}" fill="none" stroke="{col}" stroke-width="3"{da}/>')
    for f in fl:
        y = ry(f)
        s.append(f'<path d="M{xr},{y} L{COLX["AA"]+HW/2},{y}" fill="none" stroke="{col}" stroke-width="3"{da}/>')
        s.append(f'<circle cx="{xr}" cy="{y}" r="3.6" fill="{col}"/>')
    pass

# left labels: relay names
for i, (rn, rname, col, dash, c86, c85, fl, later) in enumerate(relays):
    y = (ry(2 * i + 1) + ry(2 * i + 2)) / 2
    s.append(f'<text x="190" y="{y-3}" text-anchor="end" font-size="16" font-weight="800" fill="{col}">{rn}</text>')
    s.append(f'<text x="190" y="{y+14}" text-anchor="end" font-size="11.5" fill="#000">{rname}</text>')
# right labels: fuse numbers and ratings
for r in range(1, 11):
    rel = next(x for x in relays if r in x[6])
    s.append(f'<text x="804" y="{ry(r)+1}" font-size="14" font-weight="800">F{r}</text>')
    s.append(f'<text x="840" y="{ry(r)+1}" font-size="12">{fuses[r][0]}</text>')
    s.append(f'<text x="804" y="{ry(r)+15}" font-size="10" fill="#333">{fuses[r][1]}</text>')
s.append('</svg>')
open(out, 'w').write('\n'.join(s))
