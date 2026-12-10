"""Blender (bpy) helper: flood-fill near-white background from the image border to transparent.
Usage: blender -b --python art/key_white.py -- in.png out.png"""
import sys, bpy, numpy as np
from collections import deque
src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
img = bpy.data.images.load(src)
w, h = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
lum_min = px[:, :, :3].min(axis=2)
bg = lum_min > 0.88  # near-white
seen = np.zeros((h, w), bool)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        if bg[y, x] and not seen[y, x]:
            seen[y, x] = True; q.append((y, x))
for y in range(h):
    for x in (0, w - 1):
        if bg[y, x] and not seen[y, x]:
            seen[y, x] = True; q.append((y, x))
while q:
    y, x = q.popleft()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ny, nx = y + dy, x + dx
        if 0 <= ny < h and 0 <= nx < w and bg[ny, nx] and not seen[ny, nx]:
            seen[ny, nx] = True; q.append((ny, nx))
px[seen, 3] = 0.0
# soften the 1-px fringe next to removed background
edge = np.zeros_like(seen)
edge[1:, :] |= seen[:-1, :]; edge[:-1, :] |= seen[1:, :]; edge[:, 1:] |= seen[:, :-1]; edge[:, :-1] |= seen[:, 1:]
fringe = edge & ~seen & (lum_min > 0.7)
px[fringe, 3] = 0.45
out = bpy.data.images.new("keyed", w, h, alpha=True)
out.pixels[:] = px.ravel()
img = out
img.filepath_raw = dst
img.file_format = "PNG"
bpy.context.scene.render.image_settings.color_mode = "RGBA"
img.save()
print("KEYED", w, h, int(seen.sum()))
