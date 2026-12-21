"""
make_guide_pdf.py - joins docs/*.md into one PDF guide (docs/Project_Guide.pdf).
Needs pandoc and wkhtmltopdf.  Each chapter starts on a new page and
headings are kept together with the text that follows them.
"""
import glob, os, re, subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
DOCS = os.path.join(HERE, "..", "docs")

CSS = """
body{font-family:"DejaVu Sans",Arial,sans-serif;font-size:10.5pt;line-height:1.45;color:#161616;margin:0}
h1{font-size:19pt;color:#163d7a;border-bottom:2px solid #163d7a;padding-bottom:4px;page-break-before:always;margin-top:0}
h1.first{page-break-before:avoid}
h2{font-size:13.5pt;color:#163d7a;margin:20px 0 6px}
h3{font-size:11.5pt;margin:14px 0 4px}
p{margin:0 0 8px}
table{border-collapse:collapse;width:100%;margin:6px 0 12px;font-size:9.3pt}
tr{page-break-inside:avoid}
th,td{border:1px solid #bbb;padding:4px 6px;text-align:left;vertical-align:top}
th{background:#e9eef7}
code{font-family:"DejaVu Sans Mono",monospace;font-size:8.8pt;background:#f2f2f2;padding:0 2px}
pre{background:#f6f6f6;border:1px solid #ddd;padding:7px;font-size:8.3pt;line-height:1.3;page-break-inside:avoid;white-space:pre-wrap}
pre code{background:none;font-size:8.3pt}
img{max-width:100%;max-height:300px;page-break-inside:avoid}
figure{margin:8px 0;text-align:center;page-break-inside:avoid}
figcaption{display:none}
.keep{page-break-inside:avoid}
.cover{text-align:center;padding-top:200px}
.cover h1{border:none;font-size:26pt;page-break-before:avoid}
"""

COVER = """<div class="cover">
<h1 class="first">FPGA-Based Image Processing System</h1>
<p style="font-size:14pt">Project Guide: how it works, explained from the basics</p>
<p>EEE F314 FPGA-Based System Design · Group 3 · Section P2<br>BITS Pilani, Hyderabad Campus</p>
<p style="margin-top:40px">a teammate · a teammate · a teammate · Vaibhav Panda</p>
</div>"""

parts = []
for md in sorted(glob.glob(os.path.join(DOCS, "[0-9][0-9]_*.md"))):
    html = subprocess.run(["pandoc", md, "-f", "gfm", "-t", "html"], capture_output=True, text=True, check=True).stdout
    parts.append(html)
body = "\n".join(parts)

# keep every h2/h3 on the same page as the block that follows it
block = r"(<(p|table|pre|ul|ol|figure|div)[^>]*>.*?</\4>)"
body = re.sub(r"(<h[23][^>]*>.*?</h[23]>)\s*" + block.replace(r"\4", r"\3"),
              lambda m: f'<div class="keep">{m.group(1)}{m.group(2)}</div>', body, flags=re.S)

html = f"<!doctype html><html><head><meta charset='utf-8'><style>{CSS}</style></head><body>{COVER}{body}</body></html>"
src = os.path.join(DOCS, "_guide.html")
open(src, "w").write(html)
out = os.path.join(DOCS, "Project_Guide.pdf")
subprocess.run(["wkhtmltopdf", "--quiet", "--enable-local-file-access", "-s", "A4",
                "-T", "16mm", "-B", "16mm", "-L", "16mm", "-R", "16mm",
                "--footer-center", "[page]", "--footer-font-size", "8", src, out])
os.remove(src)
print("wrote", out)
