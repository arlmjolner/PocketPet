"""Import a visually reviewed atlas from the official OpenAI Hatch Pet workflow."""

import argparse
from pathlib import Path
import subprocess
import sys

from PIL import Image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("skill", type=Path, help="Official hatch-pet skill directory")
    parser.add_argument("atlas", type=Path, help="Approved spritesheet.webp or PNG")
    args = parser.parse_args()
    validator = args.skill / "scripts" / "validate_atlas.py"
    subprocess.run([sys.executable, str(validator), str(args.atlas)], check=True)

    assets = Path(__file__).resolve().parents[1] / "assets"
    with Image.open(args.atlas) as image:
        image.convert("RGBA").save(assets / "hatch-atlas.png", "PNG")
    (assets / "hatch.ts").write_text(
        "import type { ImageSourcePropType } from 'react-native';\n"
        "export const atlas: ImageSourcePropType = require('./hatch-atlas.png');\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
