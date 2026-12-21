"""Summarise Yosys 'stat' output files into one table (estimates only)."""
import re, sys, glob
def last_block(path):
    txt = open(path).read()
    blocks = txt.split("Number of cells:")
    return blocks[-1]
def count(block, prim):
    return sum(int(n) for p, n in re.findall(r"^\s*(\w+)\s+(\d+)", block, re.M) if re.fullmatch(prim, p))
rows = []
for f in sorted(glob.glob("sim/yosys_v*_dsp*.txt")):
    v, d = re.findall(r"v(\d)_dsp(\d)", f)[0]
    b = last_block(f)
    rows.append((("sequential" if v == "0" else "parallel"), ("DSP allowed" if d == "1" else "LUTs only"),
                 count(b, "DSP48E1"), count(b, r"LUT\d"), count(b, r"FD\w+"), count(b, r"RAM\w+"), count(b, "CARRY4")))
print(f"{'variant':<11}{'mode':<13}{'DSP48':>6}{'LUT':>7}{'FF':>6}{'LUTRAM':>8}{'CARRY4':>8}")
for r in rows: print(f"{r[0]:<11}{r[1]:<13}{r[2]:>6}{r[3]:>7}{r[4]:>6}{r[5]:>8}{r[6]:>8}")
