#!/usr/bin/env python3
"""앱 아이콘 원본 한 장으로 웹, 안드로이드, macOS, Windows 아이콘을 만듭니다.

원본은 iOS 아이콘에 들어 있는 1024px 그림입니다. 바탕을 걷어내고 리본만 남긴 뒤
플랫폼마다 정해진 크기와 여백에 맞춰 다시 놓습니다.

    pip install pillow numpy
    python3 tool/build_icons.py
"""

import json
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = "ios/Runner/Assets.xcassets/AppIcon.appiconset/ItunesArtwork@2x.png"

INK = (17, 18, 28)


def path(*parts):
    full = os.path.join(ROOT, *parts)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    return full


def ribbon():
    """바탕을 투명하게 걷어낸 리본. 가장자리의 섞인 색도 되돌립니다."""
    image = Image.open(path(SOURCE)).convert("RGB")
    rgb = np.asarray(image).astype(float)
    ink = np.array(INK, float)
    distance = np.sqrt(((rgb - ink) ** 2).sum(2))
    alpha = np.clip((distance - 14) / 100, 0, 1)
    # 리본 안쪽의 어두운 접힌 자리는 비치지 않게 채웁니다.
    solid = Image.fromarray((alpha > 0.5).astype(np.uint8) * 255)
    core = solid.filter(ImageFilter.MinFilter(5))
    alpha = np.maximum(alpha, np.asarray(core) / 255.0)
    color = (rgb - (1 - alpha[..., None]) * ink) / np.maximum(alpha[..., None], 0.02)
    out = np.dstack([np.clip(color, 0, 255), alpha * 255]).round().astype(np.uint8)
    cut = Image.fromarray(out, "RGBA")
    return cut.crop(cut.getchannel("A").point(lambda a: 255 * (a > 8)).getbbox())


def silhouette(art):
    """안드로이드 테마 아이콘에 쓰는 한 가지 색 그림. 접힌 자리는 틈으로 남깁니다."""
    rgba = np.asarray(art).astype(float)
    r, g, b, a = (rgba[..., i] for i in range(4))
    fold = np.clip((b - g - 95) / 40, 0, 1) * np.clip((r - g - 14) / 30, 0, 1)
    alpha = Image.fromarray((a * (1 - fold)).round().astype(np.uint8))
    white = Image.new("L", art.size, 255)
    return Image.merge("RGBA", (white, white, white, alpha))


def place(canvas, art, width):
    """리본의 폭이 [width]가 되도록 한가운데에 놓습니다."""
    size = (round(width), round(width * art.height / art.width))
    small = art.resize(size, Image.LANCZOS)
    at = ((canvas.width - size[0]) // 2, (canvas.height - size[1]) // 2)
    canvas.alpha_composite(small, at)
    return canvas


def squircle(size, box, power=5):
    """모서리가 부드럽게 이어지는 둥근 네모 모양의 마스크."""
    scale = 4
    n = size * scale
    axis = (np.arange(n) + 0.5) / n * 2 - 1
    r = box / size
    x = np.abs(axis / r) ** power
    inside = (x[None, :] + x[:, None]) <= 1
    return Image.fromarray(inside.astype(np.uint8) * 255).resize((size, size), Image.BOX)


def tile(art, size, *, box=1.0, width=0.60, shadow=False):
    """바탕이 있는 아이콘 하나. [box]는 전체에서 바탕이 차지하는 폭입니다."""
    mask = squircle(size, size * box)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    if shadow:
        blur = mask.filter(ImageFilter.GaussianBlur(size * 0.012))
        blur = ImageChops.offset(blur, 0, round(size * 0.010)).point(lambda a: a * 3 // 10)
        out.paste(Image.new("RGBA", out.size, (0, 0, 0, 255)), (0, 0), blur)
    out.paste(Image.new("RGBA", out.size, INK + (255,)), (0, 0), mask)
    return place(out, art, size * box * width)


def full(art, size, width):
    return place(Image.new("RGBA", (size, size), INK + (255,)), art, size * width)


def main():
    art = ribbon()

    # 웹
    tile(art, 48, width=0.72).save(path("web/favicon.png"), optimize=True)
    for size in (192, 512):
        tile(art, size).save(path(f"web/icons/Icon-{size}.png"), optimize=True)
        full(art, size, 0.50).convert("RGB").save(
            path(f"web/icons/Icon-maskable-{size}.png"), optimize=True)
    full(art, 180, 0.60).convert("RGB").save(
        path("web/icons/apple-touch-icon.png"), optimize=True)

    # 안드로이드: 108dp 가운데 72dp만 보이고, 모양은 기기가 정합니다.
    mono = silhouette(art)
    for name, scale in {
        "mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4,
    }.items():
        size = round(108 * scale)
        for layer, picture in {"foreground": art, "monochrome": mono}.items():
            canvas = Image.new("RGBA", (size, size), (255, 255, 255, 0))
            place(canvas, picture, 44 * scale).save(
                path(f"android/app/src/main/res/mipmap-{name}/ic_launcher_{layer}.png"),
                optimize=True)

    # macOS: 1024 가운데 824만 바탕으로 쓰고 그림자를 둡니다.
    for size in (16, 32, 64, 128, 256, 512, 1024):
        tile(art, size, box=824 / 1024, width=0.62, shadow=True).save(
            path(f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{size}.png"),
            optimize=True)

    # Windows
    sizes = (16, 20, 24, 32, 40, 48, 64, 256)
    icons = [tile(art, s, width=0.74 if s < 48 else 0.62) for s in sizes]
    icons[-1].save(
        path("windows/runner/resources/app_icon.ico"),
        sizes=[(s, s) for s in sizes], append_images=icons[:-1])


if __name__ == "__main__":
    main()
