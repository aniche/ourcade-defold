#!/usr/bin/env python3
"""
Combines 4 animation spritesheets (player_idle.png, player_walk.png,
player_punch.png, player_kick.png) into a single composite sheet.

Input:  4 spritesheet PNGs, each 848x848 (2x2 grid of 424x424 frames)
Output: 1696x1696 RGBA PNG (4 cols x 4 rows)

Row layout: idle, walk, punch, kick
Column layout: frame 0, 1, 2, 3

Usage:
    python3 build_remote_spritesheet.py <input_dir> <output_png>

Example:
    python3 build_remote_spritesheet.py ./sponge-bob ./sponge-bob_composite.png

The input_dir should contain:
    player_idle.png, player_walk.png, player_punch.png, player_kick.png
"""

import sys
import os
from PIL import Image

FRAME_SIZE = 424
ANIMS = ["idle", "walk", "punch", "kick"]
FRAMES_PER_ANIM = 4  # 2x2 grid per spritesheet

def extract_frames(sheet_path):
    """Extract 4 frames from a 2x2 spritesheet (top-left to bottom-right)."""
    sheet = Image.open(sheet_path).convert("RGBA")
    frames = []
    for row in range(2):
        for col in range(2):
            x = col * FRAME_SIZE
            y = row * FRAME_SIZE
            frame = sheet.crop((x, y, x + FRAME_SIZE, y + FRAME_SIZE))
            frames.append(frame)
    return frames

def main():
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <input_dir> <output_png>")
        sys.exit(1)

    input_dir = sys.argv[1]
    output_path = sys.argv[2]

    composite = Image.new("RGBA", (FRAMES_PER_ANIM * FRAME_SIZE, len(ANIMS) * FRAME_SIZE), (0, 0, 0, 0))

    for row, anim in enumerate(ANIMS):
        sheet_path = os.path.join(input_dir, f"player_{anim}.png")
        if not os.path.exists(sheet_path):
            print(f"  WARNING: missing {sheet_path}, leaving row blank")
            continue

        frames = extract_frames(sheet_path)
        for col, frame in enumerate(frames):
            x = col * FRAME_SIZE
            y = row * FRAME_SIZE
            composite.paste(frame, (x, y))
            print(f"  {anim} frame {col} -> ({x}, {y})")

    composite.save(output_path, "PNG")
    print(f"\nSaved {output_path} ({composite.size[0]}x{composite.size[1]})")

if __name__ == "__main__":
    main()
