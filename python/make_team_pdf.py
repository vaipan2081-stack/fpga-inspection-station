"""
make_team_pdf.py - builds docs/team/Team_Guide.pdf from docs/team/Team_Guide.md.
Each member's chapter gets its own colour (same colours as the diagram).
Needs pandoc and wkhtmltopdf.
"""
import os, re, subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
TEAM = os.path.join(HERE, "..", "docs", "team")

COLOURS = {"a teammate": "#1f6fb2", "a teammate": "#d9731a", "a teammate": "#2e8b57", "Vaibhav": "#7b4bb7"}

CSS = """
body{font-family:"DejaVu Sans",Arial,sans-serif;font-size:9.6pt;line-height:1.38;color:#161616;margin:0}
h1{font-size:15pt;color:#163d7a;border-bottom:2px solid #163d7a;padding-bottom:3px;margin:16px 0 8px}
h3{font-size:10.6pt;margin:11px 0 3px}
p{margin:0 0 6px} ul{margin:0 0 6px;padding-left:20px} li{margin:1px 0}
table{border-collapse:collapse;width:100%;margin:4px 0 9px;font-size:8.8pt}
table,tr{page-break-inside:avoid}
th,td{border:1px solid #bbb;padding:3px 5px;text-align:left;vertical-align:top}
th{background:#e9eef7}
code{font-family:"DejaVu Sans Mono",monospace;font-size:8.4pt;background:#f2f2f2;padding:0 2px}
pre{background:#f7f7f7;border:1px solid #ddd;border-left:4px solid #999;padding:5px 7px;font-size:8pt;line-height:1.28;page-break-inside:avoid;white-space:pre-wrap;margin:4px 0 7px}
pre code{background:none;font-size:8pt}
img{width:100%;page-break-inside:avoid}
.keep{page-break-inside:avoid}
.member{page-break-before:always}
.tag{display:inline-block;color:#fff;font-weight:bold;font-size:8.5pt;padding:2px 8px;border-radius:3px;margin-bottom:4px}
.cover{border-bottom:3px solid #163d7a;padding-bottom:8px;margin-bottom:6px}
.cover .t{font-size:18pt;font-weight:bold;color:#163d7a}
"""
for name, c in COLOURS.items():
    CSS += f".m-{name} h1{{color:{c};border-color:{c}}} .m-{name} h3{{color:{c}}} .m-{name} pre{{border-left-color:{c}}} .m-{name} th{{background:{c}22}}\n"

COVER = """<div class="cover"><div class="t">FPGA Image Processing System: Team Guide</div>
EEE F314 FPGA-Based System Design · Group 3 · Section P2 · BITS Pilani, Hyderabad Campus<br>
<b style="color:#1f6fb2">a teammate</b> (input, memory) ·
<b style="color:#d9731a">a teammate</b> and <b style="color:#2e8b57">a teammate</b> (convolution, display and board, together) ·
<b style="color:#7b4bb7">Vaibhav Panda</b> (control, histogram, tests)<br>
<i>Everyone reads chapters 1-3 and 8-9. Each member studies their own coloured chapter.</i></div>"""

md = os.path.join(TEAM, "Team_Guide.md")
body = subprocess.run(["pandoc", md, "-f", "gfm", "-t", "html"], capture_output=True, text=True, check=True).stdout

# keep every h3 together with the block after it
block = r"(<(p|table|pre|ul|ol)[^>]*>.*?</\3>)"
body = re.sub(r"(<h3[^>]*>.*?</h3>)\s*" + block, lambda m: f'<div class="keep">{m.group(1)}{m.group(2)}</div>', body, flags=re.S)

# split into chapters; colour the member chapters and start each on a new page
chunks = re.split(r"(?=<h1)", body)
out = []
for ch in chunks:
    head = re.match(r"<h1[^>]*>(.*?)</h1>", ch, re.S)
    names = sorted((head.group(1).find(n), n) for n in COLOURS if head and n in head.group(1))
    who = names[0][1] if names else None          # chapter colour = first name in the heading
    if who:
        label = " + ".join(n.upper() for _, n in names)
        tag = f'<span class="tag" style="background:{COLOURS[who]}">OWNER{"S" if len(names) > 1 else ""}: {label}</span>'
        ch = ch.replace("</h1>", "</h1>" + tag, 1)
        out.append(f'<div class="member m-{who}">{ch}</div>')
    elif head and head.group(1)[:2] in ("2.", "8."):
        out.append(f'<div class="member">{ch}</div>')    # common questions start a fresh page
    else:
        out.append(ch)

html = f"<!doctype html><html><head><meta charset='utf-8'><style>{CSS}</style></head><body>{COVER}{''.join(out)}</body></html>"
src = os.path.join(TEAM, "_team.html")
open(src, "w").write(html)
pdf = os.path.join(TEAM, "Team_Guide.pdf")
subprocess.run(["wkhtmltopdf", "--quiet", "--enable-local-file-access", "-s", "A4",
                "-T", "13mm", "-B", "13mm", "-L", "14mm", "-R", "14mm",
                "--footer-center", "Group 3 · Team Guide · page [page] of [topage]", "--footer-font-size", "7",
                src, pdf])
os.remove(src)
print("wrote", pdf)
