"""Загружает текстуры рельефа в Roblox (Open Cloud) и записывает их ID в assets/textures/materials.json,
затем обновляет default.project.json (sync_project.py).

Нужен API-ключ Open Cloud: create.roblox.com → Dashboard → Credentials (API Keys) → Create API Key,
доступ «Assets API»: Read + Write, IP — свой (или 0.0.0.0/0). Ключ берётся из переменной окружения, в файлы не пишется.

PowerShell:
  $env:ROBLOX_API_KEY = "<ключ>"
  python tools/textures/upload.py --user-id <твой UserId>        # или --group-id <id группы>, если игра в группе
Повторный запуск загружает только то, у чего ещё нет ID (--force — всё заново, например после generate.py).

ВАЖНО: Open Cloud создаёт Decal, а ColorMap/NormalMap нужен ID картинки внутри него
(иначе «Asset type does not match requested type»). Скрипт пишет ID декалей в colorDecal/normalDecal;
ID картинок достаёт команда в Command Bar Studio (режим редактирования) — её печатает этот скрипт в конце.
Вывод «SWMAP decal=rbxassetid://image …» из Output вставить в: python tools/textures/apply_map.py "<строка>"
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time

import requests

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEX = os.path.join(ROOT, "assets", "textures")
SPEC = os.path.join(TEX, "materials.json")
API = "https://apis.roblox.com/assets/v1"


def upload(key: str, creator: dict, path: str, name: str) -> str:
    request = {
        "assetType": "Decal",  # Open Cloud отдаёт ID самой картинки — подходит для ColorMap / NormalMap
        "displayName": name,
        "description": "SlimeWorld terrain texture",
        "creationContext": {"creator": creator},
    }
    with open(path, "rb") as f:
        r = requests.post(
            f"{API}/assets",
            headers={"x-api-key": key},
            files={"request": (None, json.dumps(request)), "fileContent": (os.path.basename(path), f, "image/png")},
            timeout=60,
        )
    if r.status_code >= 300:
        raise RuntimeError(f"upload {name}: HTTP {r.status_code} {r.text[:300]}")
    op = r.json()
    for _ in range(60):
        if op.get("done"):
            asset_id = op.get("response", {}).get("assetId")
            if not asset_id:
                raise RuntimeError(f"upload {name}: no assetId in {op}")
            return f"rbxassetid://{asset_id}"
        time.sleep(2)
        op_id = op.get("operationId") or op["path"].split("/")[-1]
        r = requests.get(f"{API}/operations/{op_id}", headers={"x-api-key": key}, timeout=30)
        r.raise_for_status()
        op = r.json()
    raise RuntimeError(f"upload {name}: timed out waiting for moderation/processing")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--user-id")
    ap.add_argument("--group-id")
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()
    key = os.environ.get("ROBLOX_API_KEY", "")
    if not key:
        sys.exit("Set ROBLOX_API_KEY first (see the top of this file).")
    if bool(args.user_id) == bool(args.group_id):
        sys.exit("Pass exactly one of --user-id or --group-id.")
    creator = {"userId": str(args.user_id)} if args.user_id else {"groupId": str(args.group_id)}

    spec = json.load(open(SPEC, encoding="utf-8"))
    for m in spec["materials"]:
        jobs = [("colorId", "color")] + ([("normalId", "normal")] if m["normal"] else [])
        for field, kind in jobs:
            if m.get(field) and not args.force:
                continue
            path = os.path.join(TEX, f"{m['file']}_{kind}.png")
            decal = upload(key, creator, path, f"SW_{m['file']}_{kind}")
            m[field.replace("Id", "Decal")] = decal
            m[field] = ""  # ID картинки — после apply_map.py
            print(f"{m['file']}_{kind}: decal {decal}")
            with open(SPEC, "w", encoding="utf-8", newline="\n") as f:
                json.dump(spec, f, ensure_ascii=False, indent="\t")
                f.write("\n")
    ids = [re.sub(r"\D", "", m[k]) for m in spec["materials"] for k in ("colorDecal", "normalDecal") if m.get(k) and not m.get(k.replace("Decal", "Id"))]
    if ids:
        print("\nPaste into Studio Command Bar (edit mode), then run apply_map.py with the SWMAP line from Output:\n")
        print(
            "local I=game:GetService('InsertService') local out={} for _,id in {" + ",".join(ids) + "} do "
            "local ok,m=pcall(function() return I:LoadAsset(id) end) local d=ok and m:FindFirstChildWhichIsA('Decal',true) "
            "table.insert(out, id..'='..(d and d.Texture or 'ERR')) if ok then m:Destroy() end end print('SWMAP '..table.concat(out,' '))"
        )
    else:
        subprocess.run([sys.executable, os.path.join(os.path.dirname(__file__), "sync_project.py")], check=True)
        print("Done. In Studio: Rojo → Disconnect → Connect, then Play.")


if __name__ == "__main__":
    main()
