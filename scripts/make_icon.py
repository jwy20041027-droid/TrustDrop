#!/usr/bin/env python3
"""Build the TrustDrop app icon from a white shield glyph + a custom gradient tile."""
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "Resources"
SHIELD = HERE / "icon_shield_white.png"
S = 2048  # supersampled canvas


def rounded_mask(size, inset, radius):
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    d.rounded_rectangle((inset, inset, size - inset, size - inset), radius=radius, fill=255)
    return m


def gradient_tile():
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    u = x / (S - 1)
    v = y / (S - 1)
    # Diagonal cobalt gradient: bright azure at top-left, deep royal blue bottom-right.
    t = np.clip((u * 0.42 + v * 0.72), 0, 1)[..., None]
    c0 = np.array([45, 132, 255], dtype=np.float32)
    c1 = np.array([8, 58, 196], dtype=np.float32)
    rgb = c0 * (1 - t) + c1 * t

    # Soft cyan glow in the upper-right.
    d1 = np.sqrt((x - S * 0.80) ** 2 + (y - S * 0.17) ** 2) / (S * 0.48)
    g1 = np.clip(1 - d1, 0, 1) ** 2.1
    rgb = rgb + g1[..., None] * np.array([75, 215, 255]) * 0.44

    # Indigo glow in the lower-left for depth.
    d2 = np.sqrt((x - S * 0.10) ** 2 + (y - S * 0.95) ** 2) / (S * 0.55)
    g2 = np.clip(1 - d2, 0, 1) ** 2.2
    rgb = rgb + g2[..., None] * np.array([92, 86, 255]) * 0.24

    # Gentle vertical vignette toward the base.
    vignette = 1.0 - 0.11 * (v ** 2.4)
    rgb = rgb * vignette[..., None]
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(rgb, "RGB").convert("RGBA")


def shadow_layer(mask, blur, offset, opacity, color=(5, 18, 55)):
    # Drop shadow from a mask, shifted and blurred.
    base = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh = Image.new("L", (S, S), 0)
    sh.paste(mask, (0, offset))
    sh = sh.filter(ImageFilter.GaussianBlur(blur)).point(lambda p: int(p * opacity))
    base.putalpha(sh)
    solid = Image.new("RGBA", (S, S), color + (255,))
    solid.putalpha(sh)
    return solid


def main():
    inset, radius = 148, 410
    mask = rounded_mask(S, inset, radius)

    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    # Outer drop shadow.
    shadow = shadow_layer(mask, blur=42, offset=34, opacity=0.30)
    canvas.alpha_composite(shadow)

    tile = gradient_tile()
    tile.putalpha(mask)
    canvas.alpha_composite(tile)

    # Glass highlight: a soft diagonal sheen across the top-left.
    sheen = Image.new("L", (S, S), 0)
    sd = ImageDraw.Draw(sheen)
    sd.ellipse((-S * 0.25, -S * 0.52, S * 0.95, S * 0.36), fill=58)
    sheen = sheen.filter(ImageFilter.GaussianBlur(95))
    # Clip sheen to tile.
    sheen = Image.fromarray((np.array(sheen, dtype=np.float32) * (np.array(mask, dtype=np.float32) / 255.0)).astype(np.uint8), "L")
    sheen_rgba = Image.new("RGBA", (S, S), (255, 255, 255, 255))
    sheen_rgba.putalpha(sheen)
    canvas.alpha_composite(sheen_rgba)

    # Inner rim highlight and bottom inner shadow.
    rim = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rim_mask = rounded_mask(S, inset + 7, radius - 7)
    inner = rounded_mask(S, inset + 16, radius - 16)
    rim_arr = np.array(rim_mask, dtype=np.int16) - np.array(inner, dtype=np.int16)
    alpha = np.clip(rim_arr, 0, 255).astype(np.uint8)
    # Fade rim brightness from top to bottom.
    yy = np.linspace(1.0, 0.10, S, dtype=np.float32)[:, None]
    alpha = (alpha.astype(np.float32) * yy).astype(np.uint8)
    rim_rgba = Image.new("RGBA", (S, S), (255, 255, 255, 255))
    rim_rgba.putalpha(Image.fromarray(alpha, "L"))
    canvas.alpha_composite(rim_rgba)

    # Shield glyph with soft contact shadow.
    glyph = Image.open(SHIELD).convert("RGBA")
    bbox = glyph.getbbox()
    glyph = glyph.crop(bbox)
    target_h = 1160
    target_w = int(round(glyph.width * target_h / glyph.height))
    glyph = glyph.resize((target_w, target_h), Image.LANCZOS)
    gx = (S - target_w) // 2
    gy = int(S * 0.455) - target_h // 2 + 60

    glyph_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glyph_layer.alpha_composite(glyph, (gx, gy))
    glyph_alpha = glyph_layer.getchannel("A")
    glyph_shadow_alpha = Image.new("L", (S, S), 0)
    glyph_shadow_alpha.paste(glyph_alpha, (0, 44))
    glyph_shadow_alpha = glyph_shadow_alpha.filter(ImageFilter.GaussianBlur(34)).point(lambda p: int(p * 0.34))
    glyph_shadow = Image.new("RGBA", (S, S), (3, 15, 58, 255))
    glyph_shadow.putalpha(glyph_shadow_alpha)
    # Keep the glyph shadow inside the tile.
    clip = Image.new("L", (S, S), 0)
    clip.paste(glyph_shadow_alpha, (0, 0))
    clip = Image.fromarray((np.array(clip, dtype=np.float32) * (np.array(mask, dtype=np.float32) / 255.0)).astype(np.uint8), "L")
    glyph_shadow.putalpha(clip)
    canvas.alpha_composite(glyph_shadow)

    # Slight vertical tint on the shield: pure white top, ice blue bottom.
    arr = np.array(glyph_layer, dtype=np.float32)
    yy = np.clip((np.arange(S, dtype=np.float32) - gy) / max(target_h, 1), 0, 1)[:, None]
    arr[..., 0] *= (1.0 - 0.02 * yy)
    arr[..., 1] *= (1.0 - 0.055 * yy)
    arr[..., 2] *= (1.0 - 0.015 * yy)
    tinted = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    canvas.alpha_composite(tinted)

    icon = canvas.resize((1024, 1024), Image.LANCZOS)
    OUT.mkdir(parents=True, exist_ok=True)
    icon.save(HERE / "AppIcon-1024.png")

    iconset = HERE / "AppIcon.iconset"
    iconset.mkdir(exist_ok=True)
    specs = [
        ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
    ]
    for name, px in specs:
        icon.resize((px, px), Image.LANCZOS).save(iconset / name)
    print("wrote", HERE / "AppIcon-1024.png")
    print("wrote", iconset)


if __name__ == "__main__":
    main()
