"""Blender (bpy) helper: white-on-black light effect -> white image with alpha = brightness, radial fade to edges.
Usage: blender -b --python art/lum_alpha.py -- in.png out.png [size]"""
import sys, bpy, numpy as np
args = sys.argv[sys.argv.index("--") + 1:]
src, dst = args[0], args[1]
size = int(args[2]) if len(args) > 2 else 512
img = bpy.data.images.load(src)
img.scale(size, size)
w, h = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
lum = px[:, :, :3].max(axis=2)
yy, xx = np.mgrid[0:h, 0:w]
r = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
fade = np.clip((1.0 - r) / 0.25, 0, 1)  # мягко гаснет к краю круга
out = np.ones_like(px)
out[:, :, 3] = np.clip(lum * 1.15, 0, 1) * fade
o = bpy.data.images.new("lum", w, h, alpha=True)
o.pixels[:] = out.ravel()
o.filepath_raw = dst
o.file_format = "PNG"
bpy.context.scene.render.image_settings.color_mode = "RGBA"
o.save()
print("LUMALPHA", w, h)
