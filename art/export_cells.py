"""Blender (bpy) helper: cut named cells out of a 4x4 sheet (256 px) into separate PNGs (resized).
Usage: blender -b --python art/export_cells.py -- sheet.png out_dir size name1 name2 ... (16 names, '-' to skip)"""
import sys, os, bpy
a = sys.argv[sys.argv.index("--") + 1:]
sheet, out, size, names = a[0], a[1], int(a[2]), a[3:]
os.makedirs(out, exist_ok=True)
src = bpy.data.images.load(sheet)
w, h = src.size
cell = w // 4
px = list(src.pixels[:])
for i, name in enumerate(names):
    if name == "-":
        continue
    cx, cy = (i % 4) * cell, (i // 4) * cell
    img = bpy.data.images.new(name, cell, cell, alpha=True)
    buf = [0.0] * (cell * cell * 4)
    for y in range(cell):
        sy = h - 1 - (cy + y)  # sheet top-left origin -> blender bottom-left
        dy = cell - 1 - y
        s0 = (sy * w + cx) * 4
        buf[dy * cell * 4:(dy + 1) * cell * 4] = px[s0:s0 + cell * 4]
    img.pixels[:] = buf
    img.scale(size, size)
    img.filepath_raw = os.path.join(out, name + ".png")
    img.file_format = "PNG"
    img.save()
print("EXPORTED", len([n for n in names if n != "-"]))
