#!/usr/bin/env python3
"""Generate SDF (Signed Distance Field) atlases from RPG_CN.ttf.

Two modes:
  --game-mode    Generate SDF atlases matching the game's encoding (codes 300-379)
                 Uses a mapping file to map game codes → real Unicode characters.
  --char-mode    Generate SDF atlases for actual Chinese characters extracted from state files.

Usage:
  python3 generate_sdf_atlas.py --char-mode          # Use extracted characters from state files
  python3 generate_sdf_atlas.py --game-mode           # Use game encoding (needs mapping file)
  python3 generate_sdf_atlas.py --char-mode --output DIR  # Custom output directory
"""

import sys
import os
import json
from pathlib import Path
from PIL import Image, ImageFont, ImageDraw
import numpy as np

# ── config ─────────────────────────────────────────────────────────
FONT_PATH = "assets/fonts/RPG_CN.ttf"
OUTPUT_DIR = "assets/fonts"
ATLAS_SIZE = 1024          # atlas image size (pixels)
CHAR_RENDER_SIZE = 64      # render each char at this size before SDF
SDF_SCALE = 2.0            # SDF radius multiplier (higher = smoother edges)
CHAR_PADDING = 4           # padding between characters in atlas

# Unicode ranges for game-mode SDF atlases (10 chars per range)
GAME_RANGES = [
    (300, 309),  # TarotBook_300
    (310, 319),  # TarotBook_310
    (320, 329),  # TarotBook_320
    (330, 339),  # TarotBook_330
    (340, 349),  # TarotBook_340
    (350, 359),  # TarotBook_350
    (360, 369),  # TarotBook_360
    (370, 379),  # TarotBook_370
]

# ── helpers ────────────────────────────────────────────────────────

def load_font():
    """Load the font file."""
    if not os.path.exists(FONT_PATH):
        print(f"ERROR: Font not found: {FONT_PATH}")
        sys.exit(1)
    return ImageFont.truetype(FONT_PATH, CHAR_RENDER_SIZE)


def char_to_binary(char, font):
    """Render a single character as a binary numpy array (white on black)."""
    img = Image.new("L", (CHAR_RENDER_SIZE, CHAR_RENDER_SIZE), 0)
    draw = ImageDraw.Draw(img)

    bbox = font.getbbox(char)
    if bbox is None or (bbox[2] - bbox[0]) <= 1:
        return None

    bw = bbox[2] - bbox[0]
    bh = bbox[3] - bbox[1]

    # Center the character in the render area
    ox = (CHAR_RENDER_SIZE - bw) // 2 - bbox[0]
    oy = (CHAR_RENDER_SIZE - bh) // 2 - bbox[1]

    draw.text((ox, oy), char, fill=255)

    return np.array(img, dtype=np.float32) / 255.0


def compute_sdf(binary_arr):
    """Compute signed distance field using two-pass chamfer EDT (O(h*w)).

    Returns: numpy array of uint8 (0-255), where 128 = edge,
             >128 = inside, <128 = outside.
    """
    h, w = binary_arr.shape

    # Binary mask: 1.0 inside, 0.0 outside
    binary = (binary_arr > 0.5).astype(np.float32)

    # ── Step 1: Find boundary pixels (inside pixels adjacent to outside) ──
    # Dilate the binary mask, then boundary = inside AND NOT dilated
    dilated = np.zeros_like(binary)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            ny = np.clip(np.arange(h) + dy, 0, h - 1)
            nx = np.clip(np.arange(w) + dx, 0, w - 1)
            dilated[ny[:, None], nx] = np.maximum(dilated[ny[:, None], nx], binary[ny[:, None], nx])
    boundary = (binary > 0.5) & (dilated < 0.5)

    # ── Step 2: Chamfer distance transform (two-pass, O(h*w)) ──
    # Forward pass: top-left → bottom-right
    dist = np.full((h, w), 1e9, dtype=np.float32)
    dist[binary > 0.5] = 0.0

    for r in range(h):
        for c in range(w):
            if binary[r, c] > 0.5:
                continue
            best = dist[r, c]
            if r > 0:
                best = min(best, dist[r-1, c] + 1.0)
            if r > 0 and c > 0:
                best = min(best, dist[r-1, c-1] + 1.414)
            if r > 0 and c < w-1:
                best = min(best, dist[r-1, c+1] + 1.414)
            if c > 0:
                best = min(best, dist[r, c-1] + 1.0)
            if c < w - 1:
                best = min(best, dist[r, c+1] + 1.0)
            dist[r, c] = best

    # Backward pass: bottom-right → top-left
    for r in range(h-1, -1, -1):
        for c in range(w-1, -1, -1):
            best = dist[r, c]
            if r < h-1:
                best = min(best, dist[r+1, c] + 1.0)
            if r < h-1 and c > 0:
                best = min(best, dist[r+1, c-1] + 1.414)
            if r < h-1 and c < w-1:
                best = min(best, dist[r+1, c+1] + 1.414)
            if c > 0:
                best = min(best, dist[r, c-1] + 1.0)
            if c < w - 1:
                best = min(best, dist[r, c+1] + 1.0)
            dist[r, c] = best

    # ── Step 3: Convert to SDF (signed) ──
    sdf = dist.copy()
    sdf[~boundary & (binary < 0.5)] *= -1.0  # Outside: negate distance

    # ── Step 4: Encode as grayscale (0-255) ──
    max_radius = CHAR_RENDER_SIZE * SDF_SCALE * 0.5
    sdf_normalized = (sdf / max_radius + 1.0) * 127.5
    sdf_normalized = np.clip(sdf_normalized, 0, 255).astype(np.uint8)

    return sdf_normalized


def pack_characters_into_atlas(char_list, font):
    """Pack multiple characters into a single atlas image."""
    char_images = []  # (char, sdf_array) pairs

    for char in char_list:
        binary_arr = char_to_binary(char, font)
        if binary_arr is None:
            continue

        sdf = compute_sdf(binary_arr)
        char_images.append((char, sdf))

    if not char_images:
        return None

    # Calculate atlas layout
    max_char_w = max(sdf.shape[1] for _, sdf in char_images)
    max_char_h = max(sdf.shape[0] for _, sdf in char_images)

    # Grid layout: fit as many chars as possible
    cols = min(16, ATLAS_SIZE // (max_char_w + CHAR_PADDING))
    rows = (len(char_images) + cols - 1) // cols

    atlas_w = min(cols * (max_char_w + CHAR_PADDING), ATLAS_SIZE)
    atlas_h = min(rows * (max_char_h + CHAR_PADDING), ATLAS_SIZE)

    # Create atlas
    atlas = np.zeros((atlas_h, atlas_w), dtype=np.uint8)

    for i, (char, sdf) in enumerate(char_images):
        row = i // cols
        col = i % cols

        x = col * (max_char_w + CHAR_PADDING)
        y = row * (max_char_h + CHAR_PADDING)

        # Copy SDF data into atlas
        sh, sw = sdf.shape
        atlas[y:y+sh, x:x+sw] = sdf

    return Image.fromarray(atlas, mode="L")


def generate_char_mode():
    """Generate SDF atlases for actual Chinese characters from state files."""
    print("=== Character Mode: Generate SDF atlases for actual Chinese characters ===")

    # Load extracted character list
    char_file = "assets/data/unique_chinese_chars.json"
    if not os.path.exists(char_file):
        print(f"ERROR: Character list not found: {char_file}")
        print("Run: python3 extract_chars.py first")
        sys.exit(1)

    with open(char_file, encoding='utf-8') as f:
        data = json.load(f)

    all_chars = data['chars']
    groups = {int(k): v for k, v in data['groups'].items()}

    print(f"Total unique Chinese characters: {len(all_chars)}")
    print(f"Character groups (10-char ranges): {len(groups)}")

    font = load_font()
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    total_chars = 0
    atlases_generated = 0

    for start, chars in sorted(groups.items()):
        atlas_name = f"RPG_CN_SDF_Char_{start}_Atlas.png"
        output_path = os.path.join(OUTPUT_DIR, atlas_name)

        print(f"\nGenerating {atlas_name} (U+{start:04X}-U+{start+len(chars)-1}:04X) "
              f"[{len(chars)} chars]...")

        # Generate atlas
        atlas_img = pack_characters_into_atlas(chars, font)

        if atlas_img is None:
            print(f"  SKIPPED (no valid characters in font)")
            continue

        atlas_img.save(output_path)
        size = os.path.getsize(output_path)
        print(f"  Saved: {output_path} ({size/1024:.1f}KB)")
        total_chars += len(chars)
        atlases_generated += 1

    print(f"\n=== Summary ===")
    print(f"Total characters packed: {total_chars}")
    print(f"Atlases generated: {atlases_generated}/{len(groups)}")


def generate_game_mode(mapping_file=None):
    """Generate SDF atlases matching the game's encoding (codes 300-379).

    Uses a mapping file to map game codes → real Unicode characters.
    Mapping format: {"300": "天", "301": "地", ...}
    """
    print("=== Game Mode: Generate SDF atlases matching game encoding ===")

    # Load mapping file
    if mapping_file:
        map_path = os.path.join("assets/data", mapping_file)
    else:
        map_path = "assets/data/sdf_char_mapping.json"

    if not os.path.exists(map_path):
        print(f"ERROR: Mapping file not found: {map_path}")
        print("Create a mapping file with format:")
        print('  {"300": "天", "301": "地", ...}')
        sys.exit(1)

    with open(map_path, encoding='utf-8') as f:
        char_mapping = json.load(f)

    # Convert keys to integers
    mapping = {int(k): v for k, v in char_mapping.items()}

    font = load_font()
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    total_chars = 0
    atlases_generated = 0

    for start, end in GAME_RANGES:
        atlas_name = f"RPG_CN_SDF_TarotBook_{start}0_Atlas.png"
        output_path = os.path.join(OUTPUT_DIR, atlas_name)

        print(f"\nGenerating {atlas_name} (game codes {start}-{end})...")

        # Get characters for this range from mapping
        char_list = []
        for code in range(start, end + 1):
            if str(code) in char_mapping:
                char_list.append(char_mapping[str(code)])

        print(f"  Mapped {len(char_list)} characters from game codes {start}-{end}")

        if not char_list:
            print(f"  SKIPPED (no mapping for this range)")
            continue

        # Generate atlas
        atlas_img = pack_characters_into_atlas(char_list, font)

        if atlas_img is None:
            print(f"  SKIPPED (no valid characters in font)")
            continue

        atlas_img.save(output_path)
        size = os.path.getsize(output_path)
        print(f"  Saved: {output_path} ({size/1024:.1f}KB)")
        total_chars += len(char_list)
        atlases_generated += 1

    print(f"\n=== Summary ===")
    print(f"Total characters packed: {total_chars}")
    print(f"Atlases generated: {atlases_generated}/{len(GAME_RANGES)}")


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="Generate SDF atlases from RPG_CN.ttf")
    parser.add_argument("--char-mode", action="store_true", help="Use extracted characters from state files")
    parser.add_argument("--game-mode", action="store_true", help="Use game encoding (needs mapping file)")
    parser.add_argument("--output", default=OUTPUT_DIR, help="Output directory")
    parser.add_argument("--mapping", default=None, help="Mapping file for game mode")

    args = parser.parse_args()
    OUTPUT_DIR = args.output

    if args.char_mode:
        generate_char_mode()
    elif args.game_mode:
        generate_game_mode(args.mapping)
    else:
        print("ERROR: Specify --char-mode or --game-mode")
        parser.print_help()
        sys.exit(1)
