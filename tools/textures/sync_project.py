"""Пишет раздел MaterialService в default.project.json из assets/textures/materials.json.

MaterialVariant и подмену материалов (MaterialService.<Material>Name) нельзя задать скриптом в игре —
только в месте, поэтому их создаёт Rojo. Локальные файлы (rbxasset://) рельеф не грузит («Temp read failed»),
поэтому в проект попадают только материалы с загруженной картинкой (colorId). Без ID материал остаётся встроенным.

  python tools/textures/sync_project.py
После запуска в Studio: Rojo → Disconnect → Connect (Rojo перечитывает default.project.json только при подключении).
"""

from __future__ import annotations

import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEX = os.path.join(ROOT, "assets", "textures")
PROJECT = os.path.join(ROOT, "default.project.json")


def main():
    spec = json.load(open(os.path.join(TEX, "materials.json"), encoding="utf-8"))
    service = {"$className": "MaterialService", "$ignoreUnknownInstances": True, "$properties": {}}
    used = 0
    for m in spec["materials"]:
        if not m.get("colorId"):
            continue
        name = f"SW_{m['file']}"
        props = {
            "BaseMaterial": m["material"],
            "ColorMap": m["colorId"],
            "StudsPerTile": float(m["studs"]),
            "MaterialPattern": "Organic" if m["organic"] else "Regular",
        }
        if m["normal"] and m.get("normalId"):
            props["NormalMap"] = m["normalId"]
        service[name] = {"$className": "MaterialVariant", "$properties": props}
        service["$properties"][f"{m['material']}Name"] = name
        used += 1

    project = json.load(open(PROJECT, encoding="utf-8"))
    if used:
        project["tree"]["MaterialService"] = service
    else:
        project["tree"].pop("MaterialService", None)
    raw = open(PROJECT, "rb").read()
    newline = "\r\n" if b"\r\n" in raw else "\n"  # как в репозитории, чтобы diff был только по делу
    with open(PROJECT, "w", encoding="utf-8", newline=newline) as f:
        f.write(json.dumps(project, ensure_ascii=False, indent="\t") + "\n")
    print(f"MaterialService: {used} of {len(spec['materials'])} materials have uploaded textures")


if __name__ == "__main__":
    main()
