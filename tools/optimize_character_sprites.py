"""Rebuild optimized sheets from the original full-resolution character sprites.

Run only against the original sheets AND original character.json metadata. This
does not edit metadata: halve each changed clip's cell dimensions, double the
sprite scale and halve its top and any explicit anchors. Offsets stay unchanged.
"""
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
CHARACTERS = ("sniff", "shadowsniper", "g", "ava", "null")
ALPHA_LEVELS = 32


def clips(value):
    if isinstance(value, dict):
        if "sheet" in value and "frame_width" in value:
            yield value
        for child in value.values():
            yield from clips(child)
    elif isinstance(value, list):
        for child in value:
            yield from clips(child)


def main():
    alpha_table = [
        round(round(i * (ALPHA_LEVELS - 1) / 255) * 255 / (ALPHA_LEVELS - 1))
        for i in range(256)
    ]
    jobs = []
    for name in CHARACTERS:
        folder = ROOT / "characters" / name
        spec = json.loads((folder / "character.json").read_text(encoding="utf-8"))["sprite"]
        sheets = {}
        for clip in clips(spec):
            sheet = clip["sheet"]
            cell = (clip["frame_width"], clip["frame_height"])
            if sheet in sheets and sheets[sheet][0] != cell:
                raise ValueError(f"{sheet}: inconsistent cell dimensions")
            end = clip.get("start", 0) + clip.get("frames", 1)
            rows = clip.get("row", 0) + spec.get("directions", 1)
            previous = sheets.get(sheet, (cell, 0, 0))
            sheets[sheet] = (cell, max(previous[1], end), max(previous[2], rows))
        for sheet, ((fw, fh), columns, rows) in sheets.items():
            # The original body sheets are 254-320 x 256-320 pixels per cell.
            if fw < 250 or fh < 250 or fw % 2 or fh % 2:
                raise ValueError(f"{name}/{sheet}: expected original full-size metadata")
            path = folder / sheet
            with Image.open(path) as source:
                if (source.width % fw or source.height % fh or
                        source.width < columns * fw or source.height < rows * fh):
                    raise ValueError(f"{path}: expected full-size sheet with all referenced cells")
            jobs.append((name, sheet, path, fw, fh))
    for name, sheet, path, fw, fh in jobs:
        with Image.open(path) as source:
            image = source.convert("RGBA")
        result = Image.new("RGBA", (image.width // 2, image.height // 2))
        for y in range(0, image.height, fh):
            for x in range(0, image.width, fw):
                frame = image.crop((x, y, x + fw, y + fh))
                frame = frame.resize((fw // 2, fh // 2), Image.Resampling.LANCZOS)
                result.paste(frame, (x // 2, y // 2))
        result.putalpha(result.getchannel("A").point(alpha_table))
        result.save(path, format="WEBP", quality=80, method=5)
        print(f"{name}/{sheet}: {path.stat().st_size} bytes")


if __name__ == "__main__":
    main()
