"""Записывает ID картинок (из вывода SWMAP в Studio) в assets/textures/materials.json и обновляет проект.

  python tools/textures/apply_map.py "SWMAP 1055...=rbxassetid://7678... 1306...=rbxassetid://9618..."
"""

import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SPEC = os.path.join(ROOT, "assets", "textures", "materials.json")

mapping = dict(re.findall(r"(\d+)=rbxassetid://(\d+)", " ".join(sys.argv[1:])))
spec = json.load(open(SPEC, encoding="utf-8"))
count = 0
for m in spec["materials"]:
    for decal_key, id_key in (("colorDecal", "colorId"), ("normalDecal", "normalId")):
        decal = re.sub(r"\D", "", m.get(decal_key, ""))
        if decal in mapping:
            m[id_key] = "rbxassetid://" + mapping[decal]
            count += 1
with open(SPEC, "w", encoding="utf-8", newline="\n") as f:
    json.dump(spec, f, ensure_ascii=False, indent="\t")
    f.write("\n")
print("mapped", count)
subprocess.run([sys.executable, os.path.join(os.path.dirname(__file__), "sync_project.py")], check=True)
