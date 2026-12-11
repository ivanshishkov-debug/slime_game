"""Генератор бесшовных мультяшных текстур рельефа SlimeWorld (MaterialService → MaterialVariant).

Запуск:  python tools/textures/generate.py [--size 1024] [--only rock,grass]
Пишет assets/textures/<name>_color.png (и <name>_normal.png для каменистых) и превью-лист
assets/textures/_preview.png. Всё детерминировано (seed), повторный запуск даёт те же картинки.

Стиль: крупные мягкие пятна цвета + немного «мазков» (травинки, камешки), лёгкая постеризация —
под «Jelly Pop»: ярко, чисто, без фотореализма. Цвета — от TERRAIN_COLORS в MapService.
Бесшовность: шум — отфильтрованный белый шум через FFT (периодичен сам по себе), Voronoi и мазки — с переносом по краям.
"""

from __future__ import annotations

import argparse
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "textures")


def hexc(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)], dtype=np.float32)


# ---------- примитивы ----------


def noise(n: int, scale: float, rng: np.random.Generator) -> np.ndarray:
    """Плавный периодический шум 0..1; scale — размер пятен в долях текстуры."""
    white = rng.standard_normal((n, n)).astype(np.float32)
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    sigma_f = 1.0 / (2 * math.pi * scale * n)  # гаусс шириной scale·n пикселей → в частотах (циклы/пиксель)
    kernel = np.exp(-(fx**2 + fy**2) / (2 * sigma_f**2))
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * kernel))
    out -= out.min()
    out /= max(out.max(), 1e-6)
    return out


def fbm(n: int, rng: np.random.Generator, scales=(0.11, 0.05, 0.02), weights=(0.6, 0.3, 0.1)) -> np.ndarray:
    total = sum(w * noise(n, s, rng) for s, w in zip(scales, weights))
    total -= total.min()
    return total / max(total.max(), 1e-6)


def voronoi(n: int, count: int, rng: np.random.Generator, jitter=1.0):
    """Периодический Voronoi: F1, F2 (в пикселях) и номер ячейки."""
    side = int(math.ceil(math.sqrt(count)))
    pts = []
    for i in range(side):
        for j in range(side):
            pts.append(((i + 0.5 + (rng.random() - 0.5) * jitter) / side, (j + 0.5 + (rng.random() - 0.5) * jitter) / side))
    pts = np.array(pts, dtype=np.float32) * n
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32)
    f1 = np.full((n, n), 1e9, np.float32)
    f2 = np.full((n, n), 1e9, np.float32)
    cell = np.zeros((n, n), np.int32)
    for k, (px, py) in enumerate(pts):
        dx = np.abs(xs - px)
        dy = np.abs(ys - py)
        dx = np.minimum(dx, n - dx)
        dy = np.minimum(dy, n - dy)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        cell = np.where(closer, k, cell)
        f1 = np.where(closer, d, f1)
    return f1, f2, cell, len(pts)


def posterize(x: np.ndarray, levels: int, soft=0.35) -> np.ndarray:
    """Ступеньки с мягкими краями — «рисованный» переход тонов."""
    stepped = np.floor(x * levels) / max(levels - 1, 1)
    return np.clip(stepped * (1 - soft) + x * soft, 0, 1)


def mix(a: np.ndarray, b: np.ndarray, t: np.ndarray) -> np.ndarray:
    return a * (1 - t[..., None]) + b * t[..., None]


def wrap_draw(n: int, draw_fn, rng: np.random.Generator, count: int) -> np.ndarray:
    """Рисует мазки на холсте 3n×3n со смещениями и вырезает центр — бесшовно."""
    big = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(big, "RGBA")
    for _ in range(count):
        x, y = rng.random() * n, rng.random() * n
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                if -60 < x + ox < n + 60 and -60 < y + oy < n + 60:
                    draw_fn(d, x + ox, y + oy, rng)
    return np.asarray(big).astype(np.float32) / 255


def over(base: np.ndarray, layer: np.ndarray) -> np.ndarray:
    a = layer[..., 3:4]
    return base * (1 - a) + layer[..., :3] * a


def normal_from_height(h: np.ndarray, strength: float) -> np.ndarray:
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h)
    # OpenGL (Y вверх), как ждёт Roblox: зелёный канал — наклон «вверх по картинке».
    nrm = np.stack([-dx, dy, nz], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    return nrm * 0.5 + 0.5


def save(name: str, rgb: np.ndarray, kind="color"):
    os.makedirs(OUT, exist_ok=True)
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB")
    path = os.path.join(OUT, f"{name}_{kind}.png")
    img.save(path, optimize=True)
    return path


# ---------- материалы ----------


def grassy(n, rng, base, light, dark, blade_light, blade_dark, blades, blade_len):
    patches = posterize(fbm(n, rng), 4)
    col = mix(dark[None, None], light[None, None], patches)
    col = mix(col, base[None, None].repeat(n, 0).repeat(n, 1), np.full((n, n), 0.45, np.float32))
    def blade(d, x, y, r):
        c = blade_light if r.random() < 0.6 else blade_dark
        ln = blade_len * (0.6 + r.random() * 0.8) * n / 1024
        ang = r.uniform(-0.6, 0.6) - math.pi / 2
        w = max(2, int(5 * n / 1024))
        d.line([(x, y), (x + math.cos(ang) * ln, y + math.sin(ang) * ln)], fill=tuple(int(v * 255) for v in c) + (150,), width=w)
    layer = wrap_draw(n, blade, rng, blades)
    return over(col, layer)


def make_grass(n, rng):
    return grassy(n, rng, hexc("62AE3C"), hexc("82C752"), hexc("4C9230"), hexc("A4D865"), hexc("3D7D27"), 2600, 26), None


def make_leafygrass(n, rng):
    return grassy(n, rng, hexc("6DBA45"), hexc("86CA58"), hexc("58A338"), hexc("9ED66A"), hexc("4E9A33"), 900, 16), None


def make_ground(n, rng):
    base = fbm(n, rng)
    col = mix(hexc("9C7444")[None, None], hexc("C49A63")[None, None], posterize(base, 4))
    def pebble(d, x, y, r):
        s = r.uniform(4, 11) * n / 1024
        c = hexc("D8B886") if r.random() < 0.6 else hexc("85623B")
        d.ellipse([x - s, y - s * 0.75, x + s, y + s * 0.75], fill=tuple(int(v * 255) for v in c) + (210,))
    col = over(col, wrap_draw(n, pebble, rng, 520))
    h = base * 0.6
    return col, normal_from_height(h, 6)


def make_sand(n, rng):
    warp = fbm(n, rng, (0.1, 0.04), (0.7, 0.3))
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32) / n
    ripples = 0.5 + 0.5 * np.sin((ys * 9 + warp * 2.2) * 2 * math.pi)  # 9 волн — целое число, шов не виден
    t = posterize(ripples * 0.45 + fbm(n, rng) * 0.55, 4)
    col = mix(hexc("DCC283")[None, None], hexc("F6E4B2")[None, None], t)
    def speck(d, x, y, r):
        s = r.uniform(1.5, 3.5) * n / 1024
        c = hexc("C6A86B") if r.random() < 0.7 else hexc("FFF6DA")
        d.ellipse([x - s, y - s, x + s, y + s], fill=tuple(int(v * 255) for v in c) + (200,))
    return over(col, wrap_draw(n, speck, rng, 1400)), normal_from_height(ripples * 0.4, 3)


def faceted(n, rng, cells, dark, mid, light, crack, crack_width=0.07, tone_spread=0.5):
    f1, f2, cell, count = voronoi(n, cells, rng)
    tones = rng.random(count).astype(np.float32)
    tone = tones[cell]
    # Фаска: светлее к центру ячейки (свет сверху-слева), трещины по краям.
    edge = (f2 - f1) / (n / math.sqrt(cells))
    bevel = np.clip(edge / 0.25, 0, 1)
    shade = posterize(np.clip(tone * tone_spread + (1 - tone_spread) * 0.5 + (fbm(n, rng) - 0.5) * 0.35, 0, 1), 4)
    col = mix(dark[None, None], mid[None, None], shade)
    col = mix(col, light[None, None], np.clip((shade - 0.6) * 1.8, 0, 1) * bevel)
    crack_t = np.clip(1 - edge / crack_width, 0, 1)
    col = mix(col, crack[None, None], crack_t ** 1.5)
    height = bevel * 0.8 + tone * 0.2
    return col, height


def make_rock(n, rng):
    col, h = faceted(n, rng, 30, hexc("6F7A8A"), hexc("98A4B3"), hexc("BAC6D3"), hexc("4F5866"))
    return col, normal_from_height(h, 9)


def make_basalt(n, rng):
    col, h = faceted(n, rng, 42, hexc("3A2D58"), hexc("54437C"), hexc("6E5C9C"), hexc("241B38"), 0.09)
    return col, normal_from_height(h, 9)


def strata(n, rng, dark, mid, light, crack, bands):
    ys = np.mgrid[0:n, 0:n][0].astype(np.float32) / n
    warp = fbm(n, rng, (0.12, 0.05), (0.7, 0.3))
    layers = 0.5 + 0.5 * np.sin((ys * bands + warp * 1.6) * 2 * math.pi)
    t = posterize(layers * 0.6 + fbm(n, rng) * 0.4, 4)
    col = mix(dark[None, None], mid[None, None], t)
    col = mix(col, light[None, None], np.clip((t - 0.7) * 2.5, 0, 1))
    f1, f2, _, _ = voronoi(n, 14, rng)
    crack_t = np.clip(1 - (f2 - f1) / (n / math.sqrt(14)) / 0.05, 0, 1)
    col = mix(col, crack[None, None], crack_t ** 1.5 * 0.9)
    return col, normal_from_height(t * 0.6 + (1 - crack_t) * 0.4, 8)


def make_slate(n, rng):
    return strata(n, rng, hexc("3E322F"), hexc("5C4C47"), hexc("7A6660"), hexc("2A201E"), 6)


def make_sandstone(n, rng):
    return strata(n, rng, hexc("5A2E22"), hexc("824A36"), hexc("A86A4E"), hexc("3A1C14"), 7)


def make_cobblestone(n, rng):
    f1, f2, cell, count = voronoi(n, 64, rng, jitter=0.7)
    tones = rng.random(count).astype(np.float32)
    edge = (f2 - f1) / (n / 8)
    stone = np.clip(edge / 0.18, 0, 1)
    col = mix(hexc("AE9675")[None, None], hexc("DCC7A4")[None, None], posterize(tones[cell] * 0.7 + fbm(n, rng) * 0.3, 3))
    col = mix(hexc("8A7558")[None, None].repeat(n, 0).repeat(n, 1), col, stone)
    return col, normal_from_height(np.sqrt(stone), 10)


def mossy(n, rng, dark, mid, light, dots, dot_count):
    t = posterize(fbm(n, rng), 4)
    col = mix(dark[None, None], mid[None, None], t)
    col = mix(col, light[None, None], np.clip((t - 0.65) * 2.2, 0, 1))
    def dot(d, x, y, r):
        s = r.uniform(2, 6) * n / 1024
        c = dots[r.integers(len(dots))]
        d.ellipse([x - s, y - s, x + s, y + s], fill=tuple(int(v * 255) for v in c) + (190,))
    return over(col, wrap_draw(n, dot, rng, dot_count))


def make_mud(n, rng):
    return mossy(n, rng, hexc("553A86"), hexc("6D4BA6"), hexc("8664BE"), [hexc("9A7AD6"), hexc("45306E")], 500), None


def make_salt(n, rng):
    return mossy(n, rng, hexc("7258A8"), hexc("8A6CC0"), hexc("A48AD6"), [hexc("C2A8F0"), hexc("5E4790")], 700), None


def make_limestone(n, rng):
    return mossy(n, rng, hexc("6656B0"), hexc("7A68C9"), hexc("9584DC"), [hexc("B7A6F2"), hexc("54469A")], 600), None


def make_snow(n, rng):
    t = posterize(fbm(n, rng, (0.12, 0.05), (0.7, 0.3)), 3)
    col = mix(hexc("D6E3F5")[None, None], hexc("F7FAFF")[None, None], t * 0.8 + 0.2)
    def sparkle(d, x, y, r):
        s = r.uniform(1, 2.5) * n / 1024
        d.ellipse([x - s, y - s, x + s, y + s], fill=(255, 255, 255, 230))
    return over(col, wrap_draw(n, sparkle, rng, 900)), normal_from_height(t * 0.5, 4)


def make_concrete(n, rng):
    t = posterize(fbm(n, rng), 4)
    col = mix(hexc("4C4442")[None, None], hexc("736866")[None, None], t)
    def ash(d, x, y, r):
        s = r.uniform(1.5, 4) * n / 1024
        roll = r.random()
        c = hexc("FF8A3C") if roll < 0.06 else (hexc("8E8482") if roll < 0.6 else hexc("383030"))
        d.ellipse([x - s, y - s, x + s, y + s], fill=tuple(int(v * 255) for v in c) + (220,))
    return over(col, wrap_draw(n, ash, rng, 1600)), None


# Дерево для деталей (не рельеф): Roblox умножает текстуру на цвет детали, поэтому тона светлые и почти
# нейтральные — оттенок задаёт цвет забора/сарая, текстура даёт только мультяшные волокна и доски.
def grain(n, rng, bands, light, mid, dark):
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32) / n
    warp = fbm(n, rng, (0.2, 0.06), (0.75, 0.25)) * 0.6
    rings = 0.5 + 0.5 * np.sin((xs * bands + warp * 2.2) * 2 * math.pi)
    t = posterize(rings * 0.75 + noise(n, 0.03, rng) * 0.25, 4)
    col = mix(mid[None, None], light[None, None], t)
    lines = np.clip((0.08 - np.abs(rings - 0.5)) / 0.08, 0, 1) * (noise(n, 0.08, rng) > 0.35)
    col = mix(col, dark[None, None], lines * 0.55)
    return col, t


def make_wood(n, rng):
    col, t = grain(n, rng, 7, hexc("FFF6EA"), hexc("EEDDC8"), hexc("BFA68C"))
    def knot(d, x, y, r):
        w, h = r.uniform(10, 18) * n / 1024, r.uniform(22, 40) * n / 1024
        d.ellipse([x - w, y - h, x + w, y + h], fill=(178, 150, 124, 230))
        d.ellipse([x - w * 0.45, y - h * 0.45, x + w * 0.45, y + h * 0.45], fill=(150, 124, 100, 240))
    col = over(col, wrap_draw(n, knot, rng, 5))
    return col, normal_from_height(t, 3)


def make_woodplanks(n, rng):
    rows = 4
    col, t = grain(n, rng, 10, hexc("FFF4E6"), hexc("EEDCC6"), hexc("C2A990"))
    col, t = col.transpose(1, 0, 2).copy(), t.T.copy()  # волокна вдоль досок
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32)
    row = (ys // (n / rows)).astype(np.int32)
    tones = rng.uniform(0.9, 1.04, rows * 3).astype(np.float32)
    offsets = rng.random(rows).astype(np.float32) * n
    plank_len = n / 2  # длина доски делит текстуру нацело — без шва на стыке тайлов
    shifted = np.mod(xs + offsets[row], n)
    seam_x = np.mod(shifted, plank_len)
    plank = row * 3 + (shifted // plank_len).astype(np.int32)
    col = col * tones[plank][..., None]
    gap_y = np.minimum(np.mod(ys, n / rows), n / rows - np.mod(ys, n / rows))
    edge = np.minimum(gap_y, np.minimum(seam_x, plank_len - seam_x))
    gap = np.clip(1 - edge / (n / 170), 0, 1)
    bevel = np.clip(edge / (n / 60), 0, 1)
    col = col * (0.82 + 0.18 * bevel)[..., None]
    col = mix(col, hexc("6E5644")[None, None], gap * 0.85)
    return col, normal_from_height(np.sqrt(bevel) * 0.8 + t * 0.2, 10)


MATERIALS = {
    "grass": make_grass,
    "leafygrass": make_leafygrass,
    "ground": make_ground,
    "sand": make_sand,
    "rock": make_rock,
    "basalt": make_basalt,
    "slate": make_slate,
    "sandstone": make_sandstone,
    "cobblestone": make_cobblestone,
    "mud": make_mud,
    "salt": make_salt,
    "limestone": make_limestone,
    "snow": make_snow,
    "concrete": make_concrete,
    "wood": make_wood,
    "woodplanks": make_woodplanks,
}


def preview(names):
    tiles = []
    for name in names:
        img = Image.open(os.path.join(OUT, f"{name}_color.png")).convert("RGB")
        small = img.resize((256, 256), Image.LANCZOS)
        # 2×2 — видно, что шва нет.
        sheet = Image.new("RGB", (512, 512))
        for i in range(2):
            for j in range(2):
                sheet.paste(small, (i * 256, j * 256))
        canvas = Image.new("RGB", (512, 540), (30, 30, 36))
        canvas.paste(sheet, (0, 28))
        ImageDraw.Draw(canvas).text((8, 6), name, fill=(240, 240, 240))
        tiles.append(canvas)
    cols = 5
    rows = math.ceil(len(tiles) / cols)
    out = Image.new("RGB", (cols * 512, rows * 540), (30, 30, 36))
    for k, t in enumerate(tiles):
        out.paste(t, ((k % cols) * 512, (k // cols) * 540))
    out = out.resize((out.width // 2, out.height // 2), Image.LANCZOS)
    out.save(os.path.join(OUT, "_preview.png"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=1024)
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    names = [s for s in args.only.split(",") if s] or list(MATERIALS)
    for i, name in enumerate(names):
        rng = np.random.default_rng(1000 + list(MATERIALS).index(name))
        color, normal = MATERIALS[name](args.size, rng)
        save(name, color)
        if normal is not None:
            save(name, normal, "normal")
        print("ok", name)
    preview(list(MATERIALS) if not args.only else names)


if __name__ == "__main__":
    main()
