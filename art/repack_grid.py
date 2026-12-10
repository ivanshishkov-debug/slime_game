"""Blender (bpy) helper: cut icons out of an uneven AI sheet (transparent background) and repack them
into an exact grid: each icon centered and scaled to fit its cell with padding.
Usage: blender -b --python art/repack_grid.py -- in.png out.png [cols rows cell pad]"""
import sys, bpy, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
src, dst = a[0], a[1]
cols, rows, cell, pad = (int(a[2]), int(a[3]), int(a[4]), int(a[5])) if len(a) > 5 else (4, 4, 256, 10)
img = bpy.data.images.load(src)
w, h = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # top row first
mask = px[:, :, 3] > 0.05

def runs(profile, minlen):
    out, start = [], None
    for i, v in enumerate(profile):
        if v and start is None:
            start = i
        elif not v and start is not None:
            if i - start >= minlen:
                out.append((start, i))
            start = None
    if start is not None and len(profile) - start >= minlen:
        out.append((start, len(profile)))
    return out

bands = runs(mask.sum(axis=1) > 2, 20)
assert len(bands) == rows, ("rows", bands)
result = np.zeros((rows * cell, cols * cell, 4), np.float32)
for r, (y0, y1) in enumerate(bands):
    parts = runs(mask[y0:y1].sum(axis=0) > 2, 20)
    assert len(parts) == cols, ("cols in row", r, parts)
    for c, (x0, x1) in enumerate(parts):
        sub = mask[y0:y1, x0:x1]
        ys = np.nonzero(sub.any(axis=1))[0]
        crop = px[y0 + ys[0]:y0 + ys[-1] + 1, x0:x1]
        ch, cw = crop.shape[:2]
        s = (cell - 2 * pad) / max(ch, cw)
        nh, nw = max(1, round(ch * s)), max(1, round(cw * s))
        # resample (area-ish: nearest on premultiplied supersample)
        yi = np.clip(((np.arange(nh) + 0.5) / s).astype(int), 0, ch - 1)
        xi = np.clip(((np.arange(nw) + 0.5) / s).astype(int), 0, cw - 1)
        if s < 1:  # box filter for downscale
            acc = np.zeros((nh, nw, 4), np.float32)
            k = 3
            for dy in range(k):
                for dx in range(k):
                    yy = np.clip(((np.arange(nh) + (dy + 0.5) / k) / s).astype(int), 0, ch - 1)
                    xx = np.clip(((np.arange(nw) + (dx + 0.5) / k) / s).astype(int), 0, cw - 1)
                    p = crop[yy][:, xx]
                    acc[:, :, :3] += p[:, :, :3] * p[:, :, 3:4]
                    acc[:, :, 3] += p[:, :, 3]
            al = acc[:, :, 3:4]
            res = np.zeros_like(acc)
            res[:, :, :3] = np.where(al > 0, acc[:, :, :3] / np.maximum(al, 1e-6), 0)
            res[:, :, 3] = acc[:, :, 3] / (k * k)
        else:
            res = crop[yi][:, xi]
        oy = r * cell + (cell - nh) // 2
        ox = c * cell + (cell - nw) // 2
        result[oy:oy + nh, ox:ox + nw] = res
        print("ICON", r * cols + c + 1, cw, ch, "->", nw, nh)
o = bpy.data.images.new("grid", cols * cell, rows * cell, alpha=True)
o.pixels[:] = result[::-1].ravel()
o.filepath_raw = dst
o.file_format = "PNG"
bpy.context.scene.render.image_settings.color_mode = "RGBA"
o.save()
print("REPACKED", cols * cell, rows * cell)
