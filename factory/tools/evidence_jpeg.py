"""Convert evidence screenshots to the factory format: JPEG, <= 720 px wide, quality 80.

Usage:  python -I factory/tools/evidence_jpeg.py <file-or-folder> [...]

Each .png found (folders are searched recursively) is written next to itself as
<name>.jpg and the .png is deleted. Images narrower than 720 px keep their size.
Prints one line per file and a total. Needs Pillow (pip install pillow).
"""
import sys
from pathlib import Path

from PIL import Image

MAX_WIDTH = 720
QUALITY = 80


def convert(png: Path) -> tuple[int, int]:
    jpg = png.with_suffix(".jpg")
    if jpg.exists():
        raise SystemExit(f"refusing to overwrite {jpg}")
    before = png.stat().st_size
    with Image.open(png) as im:
        im = im.convert("RGB")
        if im.width > MAX_WIDTH:
            im = im.resize((MAX_WIDTH, round(im.height * MAX_WIDTH / im.width)), Image.LANCZOS)
        im.save(jpg, "JPEG", quality=QUALITY, optimize=True, progressive=True)
    png.unlink()
    return before, jpg.stat().st_size


def main(args: list[str]) -> None:
    if not args:
        raise SystemExit(__doc__)
    pngs: list[Path] = []
    for a in args:
        p = Path(a)
        pngs += sorted(p.rglob("*.png")) if p.is_dir() else [p]
    total_before = total_after = 0
    for png in pngs:
        before, after = convert(png)
        total_before += before
        total_after += after
        print(f"{png.with_suffix('.jpg')}  {before // 1024} KB -> {after // 1024} KB")
    print(f"{len(pngs)} files: {total_before / 1e6:.1f} MB -> {total_after / 1e6:.1f} MB")


if __name__ == "__main__":
    main(sys.argv[1:])
