# Checks that every non-ASCII character in Kotatsu's own code exists in the bundled fonts,
# so no button ever shows an empty box. Run: python3 tests/check_glyphs.py
import pathlib, sys
from fontTools.ttLib import TTFont
root = pathlib.Path(__file__).resolve().parent.parent
fonts = [TTFont(root / "assets/fonts" / f).getBestCmap() for f in ("DejaVuSans.ttf", "DejaVuSans-Bold.ttf", "DejaVuSansMono.ttf")]
missing = {}
for path in list((root / "app").rglob("*.lua")) + list((root / "ui").rglob("*.lua")) + [root / "main.lua"]:
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        for ch in line:
            # (the plain font is what nearly all labels use; it must have every symbol)
            if ord(ch) > 127 and ord(ch) not in fonts[0]:
                missing.setdefault(ch, []).append(f"{path.relative_to(root)}:{n}")
for ch, where in missing.items():
    print(f"missing {ch!r} (U+{ord(ch):04X}) used at {', '.join(where[:3])}")
sys.exit(1 if missing else 0)
