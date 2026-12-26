#!/usr/bin/env python3
"""앱에 넣을 서체를 만듭니다.

원본 서체에서 앱이 쓰는 글자와 축만 남겨 assets/fonts에 저장하고, 아이콘 이름을
lib/app/ui/design/app_icons.dart로 내보냅니다. 아이콘을 추가하려면 ICONS에 한 줄을
더하고 다시 실행하세요.

    npm i pretendard @fontsource-variable/roboto-flex @phosphor-icons/web
    pip install fonttools brotli
    python3 tool/build_fonts.py <node_modules 경로>
"""

import io
import json
import os
import re
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "fonts")

# Dart 이름: Phosphor 이름
ICONS = {
    "ticket": "ticket",
    "tap": "hand-tap",
    "book": "book-open",
    "gear": "gear-six",
    "plus": "plus",
    "minus": "minus",
    "bell": "bell",
    "bellOff": "bell-slash",
    "sound": "speaker-high",
    "soundOff": "speaker-slash",
    "vibrate": "vibrate",
    "voice": "user-sound",
    "flash": "lightning",
    "pip": "picture-in-picture",
    "split": "square-split-horizontal",
    "external": "arrow-square-out",
    "clock": "clock",
    "timer": "timer",
    "hourglass": "hourglass-medium",
    "check": "check",
    "checkCircle": "check-circle",
    "warning": "warning",
    "warningCircle": "warning-circle",
    "info": "info",
    "question": "question",
    "wifi": "wifi-high",
    "cellular": "cell-signal-full",
    "pulse": "pulse",
    "clipboard": "clipboard-text",
    "calendar": "calendar-blank",
    "calendarCheck": "calendar-check",
    "caretRight": "caret-right",
    "caretLeft": "caret-left",
    "caretDown": "caret-down",
    "caretUp": "caret-up",
    "arrowRight": "arrow-right",
    "arrowLeft": "arrow-left",
    "close": "x",
    "trash": "trash",
    "pencil": "pencil-simple",
    "share": "export",
    "copy": "copy",
    "play": "play",
    "pause": "pause",
    "target": "target",
    "crosshair": "crosshair",
    "metronome": "metronome",
    "seat": "seat",
    "puzzle": "puzzle-piece",
    "queue": "users-three",
    "card": "credit-card",
    "path": "path",
    "sparkle": "sparkle",
    "globe": "globe",
    "link": "link",
    "search": "magnifying-glass",
    "eye": "eye",
    "moon": "moon",
    "sun": "sun",
    "device": "device-mobile",
    "refresh": "arrows-clockwise",
    "undo": "arrow-counter-clockwise",
    "repeat": "repeat",
    "sealCheck": "seal-check",
    "trophy": "trophy",
    "chart": "chart-line-up",
    "sliders": "sliders-horizontal",
    "list": "list-checks",
    "more": "dots-three",
    "music": "music-notes",
    "baseball": "baseball",
    "school": "graduation-cap",
    "bag": "shopping-bag",
    "film": "film-slate",
    "train": "train",
    "heart": "heart",
    "star": "star",
    "bluetooth": "bluetooth",
    "fingerprint": "fingerprint",
    "shield": "shield-check",
    "palette": "palette",
    "note": "note-pencil",
    "code": "code",
    "headphones": "headphones",
    "download": "download-simple",
    "sunrise": "sun-horizon",
    "eyeOff": "eye-slash",
    "circle": "circle",
    "expand": "arrows-out-simple",
    "confetti": "confetti",
    "squares": "squares-four",
    "scissors": "scissors",
    "lock": "lock-simple",
    "countdown": "clock-countdown",
    "send": "paper-plane-tilt",
    "stack": "stack",
}


def save(font, name):
    path = os.path.join(OUT, name)
    font.save(path)
    print(f"{name}: {os.path.getsize(path) / 1024:.0f} KB")


def reload(font):
    buffer = io.BytesIO()
    font.save(buffer)
    buffer.seek(0)
    return TTFont(buffer, recalcTimestamp=False)


def shrink(font, unicodes, features):
    font.flavor = None
    options = subset.Options()
    options.layout_features = features
    options.name_IDs = ["*"]
    options.notdef_outline = True
    options.hinting = False
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=unicodes)
    subsetter.subset(font)
    return reload(font)


def rename(font, family):
    """OFL의 예약 이름(Reserved Font Name) 조항에 맞춰 수정본의 이름을 바꿉니다."""
    compact = family.replace(" ", "")
    for record in font["name"].names:
        if record.nameID in (1, 16):
            record.string = family
        elif record.nameID in (3, 4, 6, 25):
            record.string = compact


def build_text(modules):
    font = TTFont(f"{modules}/pretendard/dist/public/variable/PretendardVariable.ttf")
    hangul = [
        c for c in range(0xAC00, 0xD7A4) if len(chr(c).encode("euc_kr", "ignore")) == 2
    ]
    ranges = [
        (0x20, 0x7E), (0xA0, 0xFF), (0x2010, 0x2027), (0x2030, 0x203A), (0x20A9, 0x20A9),
        (0x2122, 0x2122), (0x2190, 0x2193), (0x2212, 0x2212), (0x2248, 0x2248),
        (0x2264, 0x2265), (0x2460, 0x2473), (0x25A0, 0x25CF), (0x3000, 0x3015),
        (0x3131, 0x318E), (0xFF01, 0xFF5E),
    ]
    unicodes = hangul + [c for lo, hi in ranges for c in range(lo, hi + 1)]
    font = shrink(font, unicodes, ["kern", "tnum", "calt", "ccmp", "case", "liga"])
    rename(font, "AllClear Sans")
    save(font, "AllClearSans.ttf")


def build_digits(modules):
    font = TTFont(
        f"{modules}/@fontsource-variable/roboto-flex/files/roboto-flex-latin-full-normal.woff2"
    )
    chars = (
        "0123456789:.,+-±%/·×°'\" ()−–—…"
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz\u2009\u00a0"
    )
    font = shrink(font, [ord(c) for c in chars], ["kern", "ccmp", "locl"])
    keep = {"wght", "wdth", "opsz"}
    drop = {a.axisTag: None for a in font["fvar"].axes if a.axisTag not in keep}
    font = instancer.instantiateVariableFont(font, drop)
    rename(font, "AllClear Digits")
    save(font, "AllClearDigits.ttf")


def build_icons(modules):
    lines = [
        "// tool/build_fonts.py가 만든 파일입니다. 직접 고치지 마세요.",
        "import 'package:flutter/widgets.dart';",
        "",
        "/// Phosphor Icons(MIT)에서 앱이 쓰는 것만 골라낸 아이콘.",
        "abstract final class AppIcons {",
    ]
    for style, folder, file, family in (
        ("", "bold", "Phosphor-Bold", "AllClearIcons"),
        ("Fill", "fill", "Phosphor-Fill", "AllClearIconsFill"),
    ):
        css = open(f"{modules}/@phosphor-icons/web/src/{folder}/style.css").read()
        codes = {
            m.group(1): int(m.group(2), 16)
            for m in re.finditer(r"\.ph-([a-z0-9-]+):before\s*\{\s*content:\s*\"\\([0-9a-f]+)\"", css)
        }
        used = {}
        for dart, name in ICONS.items():
            key = name if name in codes else f"{name}-{folder}"
            used[dart] = codes[key]
        font = TTFont(f"{modules}/@phosphor-icons/web/src/{folder}/{file}.ttf")
        font = shrink(font, list(used.values()), [])
        rename(font, family)
        save(font, f"{family}.ttf")
        for dart, code in used.items():
            lines.append(f"  static const {dart}{style} =")
            lines.append(f"      IconData(0x{code:x}, fontFamily: '{family}');")
    lines.append("}")
    path = os.path.join(ROOT, "lib", "app", "ui", "design", "app_icons.dart")
    with open(path, "w") as out:
        out.write("\n".join(lines) + "\n")


def licenses(modules):
    text = [open(f"{modules}/pretendard/dist/LICENSE.txt").read().strip()]
    text.append(open(f"{modules}/@fontsource-variable/roboto-flex/LICENSE").read().strip())
    with open(os.path.join(OUT, "OFL.txt"), "w") as out:
        out.write("\n\n--------------------------------\n\n".join(text) + "\n")


if __name__ == "__main__":
    modules = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    build_text(modules)
    build_digits(modules)
    build_icons(modules)
    licenses(modules)
