"""Generate exact normalized stroke geometry from the original artist SVG."""
import json
import math
import xml.etree.ElementTree as ET
from pathlib import Path

directory = Path(__file__).resolve().parents[1] / "assets" / "auth"
source = ET.parse(directory / "sobrano-particles-transparent.svg").getroot()
x, y, w, h = map(float, source.attrib["viewBox"].split())
unit = max(w, h)
ns = {"s": "http://www.w3.org/2000/svg"}
rows = []
for group in source.findall(".//s:g", ns):
    for line in group.findall("s:line", ns):
        a,b,c,d = (float(line.attrib[k]) for k in ("x1","y1","x2","y2"))
        rows.append([(a+c)/2/unit-(x+w/2)/unit,
                     (b+d)/2/unit-(y+h/2)/unit,
                     math.atan2(d-b,c-a),math.hypot(c-a,d-b)/unit,
                     float(line.attrib.get("stroke-width", group.attrib["stroke-width"]))/unit,
                     float(line.attrib.get("stroke-opacity","1"))])
assert len(rows) == 914, len(rows)
mark = ET.parse(directory / "sobrano-logo-transparent.svg").getroot()
assert len(mark.findall(".//s:path", ns)) == 8
target = directory.parents[1] / "lib/features/auth/presentation/particle_logo_data.dart"
target.write_text(
    "// GENERATED from assets/auth/sobrano-particles-transparent.svg. Do not edit.\n"
    "const sobranoStrokeGeometry = <List<double>>[\n"
    + "".join("  " + json.dumps(row, separators=(", ", ":")) + ",\n" for row in rows)
    + "];\n"
)
print(f"Imported {len(rows)} exact strokes from the source SVG.")
