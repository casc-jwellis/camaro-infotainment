import sys
svg = open(sys.argv[1]).read()
rows = [
 # cavity, pin, to, gauge
 ('R1 Powertrain', None),
 ('B1','30','Battery feed, through a 30 A feed fuse','12'),
 ('D1','86','Fuse F13 (5 A, constant +12 V)','18'),
 ('B2','85','ECM X1-59 (ECM grounds it)','18–20'),
 ('C1 · C2','— · 87a','Cavity plugs (C1 has no relay pin)',''),
 ('D2','87','Splice outside the box → AA1, AA2, AA3, AA4','12'),
 ('R2 Key-on', None),
 ('B3','30','Battery feed, through a 30 A feed fuse','12'),
 ('D3','86','Temporary panel IGN switch (later: latching IGN relay)','18'),
 ('B4','85','Ground (engine ground point)','18'),
 ('C3 · C4','— · 87a','Cavity plugs (C3 has no relay pin)',''),
 ('D4','87','Splice outside the box → AA5, AA6, AA7','12'),
 ('R3 Fuel pump', None),
 ('B5','30','Battery feed, through a 30 A feed fuse','12'),
 ('D5','86','ECM X1-50 (ECM supplies +12 V)','18–20'),
 ('B6','85','Ground (engine ground point)','18'),
 ('C5 · C6','— · 87a','Cavity plugs (C5 has no relay pin)',''),
 ('D6','87','AA8','12'),
 ('R4 Starter', None),
 ('B7','30','Battery feed, through a 30 A feed fuse','12'),
 ('D7','86','START button (through the brake switch)','18'),
 ('B8','85','Ground (engine ground point)','18'),
 ('C7 · C8','— · 87a','Cavity plugs (C7 has no relay pin)',''),
 ('D8','87','AA9','12'),
 ('R5 A/C (later, plug all six for now)', None),
 ('B9 D9 B10 D10','30, 86, 85, 87','Later, in that order: battery feed (30 A) · F13 · ECM X1-63 · AA10',''),
 ('Fuses: IN side (AA)', None),
 ('AA1 · AA2 · AA3 · AA4','IN','From R1 87 (D2) splice','12 · 12 · 14 · 16'),
 ('AA5 · AA6 · AA7','IN','From R2 87 (D4) splice','16 · 12 · 16'),
 ('AA8','IN','From R3 87 (D6)','12'),
 ('AA9','IN','From R4 87 (D8)','12'),
 ('AA10','IN','Later: from R5 87 (D10). Plug for now',''),
 ('Fuses: OUT side (A)', None),
 ('A1','F1 20 A','Injectors and coils 1, 3, 5, 7','12'),
 ('A2','F2 20 A','Injectors and coils 2, 4, 6, 8','12'),
 ('A3','F3 15 A','ECM X1-47 ignition','14'),
 ('A4','F4 10 A','Front O2 sensor heaters','16'),
 ('A5','F5 15 A','ECM X1-19 ignition + X1-18 wake-up (splice outside)','16'),
 ('A6','F6 20 A','6L80 ignition','12'),
 ('A7','F7 7.5 A','MAF sensor','16'),
 ('A8','F8 20 A','Fuel pump (Holley 12-300)','12'),
 ('A9','F9 30 A','Starter solenoid "S" terminal','12'),
 ('A10','F10 10 A','Later: A/C clutch. Plug for now',''),
]
trs = []
for r in rows:
    if r[1] is None:
        trs.append(f'<tr class="grp"><td colspan="5">{r[0]}</td></tr>')
    else:
        c, p, t, g = r
        plug = 'plug' in t.lower() and not t.startswith('Later')
        trs.append(f'<tr{" class=pl" if plug else ""}><td class="ck"></td><td class="cav">{c}</td><td class="pin">{p}</td><td>{t}</td><td class="g">{g}</td></tr>')
half = len(trs) // 2
# split at a group header near the middle
idx = [i for i, x in enumerate(trs) if 'R5 A/C' in x][0]
t1, t2 = trs[:idx], trs[idx:]
head = '<colgroup><col class=c1><col class=c2><col class=c3><col><col class=c5></colgroup><tr><th></th><th>Cavity</th><th>Pin</th><th>Wire goes to</th><th>AWG</th></tr>'
html = f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Engine relay box wiring</title>
<style>
@page {{ size: Letter landscape; margin: 0.4in 0.45in 0.55in; }}
* {{ box-sizing: border-box; }}
body {{ font-family: Inter, "DejaVu Sans", sans-serif; font-size: 9.5pt; color: #000; margin: 0; line-height: 1.3; }}
h1 {{ font-size: 18pt; margin: 0 0 2pt; }}
h2 {{ font-size: 12pt; margin: 0 0 3pt; border-bottom: 2pt solid #000; padding-bottom: 2pt; }}
.sub {{ font-size: 10pt; color: #333; margin-bottom: 4pt; }}
.page {{ page-break-after: always; }} .page:last-child {{ page-break-after: auto; }}
svg {{ width: 100%; height: 5.8in; display: block; }}
.key {{ font-size: 8.6pt; margin-top: 2pt; }} .key span {{ margin-right: 10pt; }}
.two {{ display: flex; gap: 12pt; margin-bottom: 7pt; }} .two > div {{ flex: 1; }} .stack .box {{ margin: 6pt 0 0; font-size: 8.4pt; padding: 3pt 6pt; }}
table {{ width: 100%; border-collapse: collapse; table-layout: fixed; }} col.c1 {{ width: 16pt; }} col.c2 {{ width: 92pt; }} col.c3 {{ width: 50pt; }} col.c5 {{ width: 62pt; }}
th {{ text-align: left; font-size: 8pt; text-transform: uppercase; background: #e6e6e6; border: .75pt solid #000; padding: 2pt 4pt; }}
td {{ border: .75pt solid #000; padding: 1pt 4pt; vertical-align: top; font-size: 8.3pt; line-height: 1.2; }}
tr.grp td {{ background: #000; color: #fff; font-weight: 800; font-size: 9pt; }}
tr.pl td {{ color: #555; }}
td.ck {{ width: 15pt; text-align: center; }} td.ck::before {{ content: ""; display: inline-block; width: 9pt; height: 9pt; border: 1pt solid #000; }}
td.cav {{ font-weight: 800; }} td.pin {{ font-weight: 700; }} td.g {{ white-space: nowrap; }}
.box {{ border: 1.5pt solid #000; padding: 4pt 7pt; margin: 0 0 6pt; }} .warn {{ border-width: 2.5pt; }}
.box p {{ margin: 0 0 3pt; }} ul {{ margin: 2pt 0 3pt 13pt; padding: 0; }} li {{ margin-bottom: 1.5pt; }}
</style></head><body>
<div class="page">
<h1>Engine relay box wiring: Bussmann RTMR 15303-4-0-4</h1>
<div class="sub"><b>Back of the box (wire side)</b>, held like your photo: "15305-4" reads upright at the bottom, relays (D C B) on the left, fuses (A AA) on the right. Each relay uses two rows: R1 = rows 1–2 … R5 = rows 9–10. Each fuse uses one row: F1 = row 1 … F10 = row 10.</div>
{svg}
<div class="key">
<span><b>Coloured lines</b> = jumper wire from a relay's 87 to the IN side of its fuses. They run on the back of the box; one wire per hole, so R1 and R2 need a splice outside the box.</span>
<span><b>Grey holes</b> = cavity plug (no wire).</span>
<span><b>Dashed</b> = R5 / F10 for A/C option B. Plug them for now.</span><span>F11–F13 go in the separate 3-way holder. Use Metri-Pack 280 sealed terminals and plug every unused hole (Delphi 12010300). Either fuse side can be IN; this sheet uses AA = IN.</span>
</div>
</div>
<div class="page">
<h2>Hole-by-hole list</h2>
<div class="two">
<div><table>{head}{"".join(t1)}</table></div>
<div><table>{head}{"".join(t2)}</table><div class="stack">
<div class="box warn"><p><b>Check the pin positions before crimping anything.</b> The map is from Bussmann's distributor datasheet (Prolec 9004), drawn for the bussed version. Push a relay into position 1, then meter the blade tips from the back:</p>
<ul><li><b>B1 to C2</b> (30 to 87a): about 0 Ω, closed at rest.</li>
<li><b>D1 to B2</b> (86 to 85, the coil): about 60–80 Ω.</li>
<li><b>B1 to D2</b> (30 to 87): open.</li></ul>
<p>If B1 to D2 reads like a coil, the map is mirrored: stop and re-check.</p></div>
<div class="box"><p><b>Relay feed fuses (new).</b> A cavity takes 12 AWG at most, and a 12 AWG feed can't be protected by the 60 A main fuse. Feed each relay's 30 (B1, B3, B5, B7) through its own <b>30 A fuse</b> at the power stud: 4 fuses now, a 5th for R5 later.</p></div>

</div>
</div>
</div>
</div>
</body></html>'''
open(sys.argv[2], 'w').write(html)
