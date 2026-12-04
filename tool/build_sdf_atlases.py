#!/usr/bin/env python3
"""Build SDF atlases from state file characters.

This script:
1. Extracts all unique Chinese characters from state JSON files
2. Generates SDF (Signed Distance Field) atlases using chamfer distance transform
3. Outputs them to assets/fonts/ for use by the Flutter app

Usage:
  python3 build_sdf_atlases.py [--output DIR] [--font PATH]

Examples:
  python3 build_sdf_atlases.py                          # Default output to assets/fonts/
  python3 build_sdf_atlases.py --output custom_fonts/   # Custom output directory
  python3 build_sdf_atlases.py --font custom_font.ttf   # Custom font file
"""

import sys
import os
import json
from pathlib import Path
from PIL import Image, ImageFont, ImageDraw
import numpy as np

# ── config ─────────────────────────────────────────────────────────
DEFAULT_FONT_PATH = "assets/fonts/RPG_CN.ttf"
DEFAULT_OUTPUT_DIR = "assets/fonts"
ATLAS_SIZE = 1024          # atlas image size (pixels)
CHAR_RENDER_SIZE = 64      # render each char at this size before SDF
SDF_SCALE = 2.0            # SDF radius multiplier (higher = smoother edges)
CHAR_PADDING = 4           # padding between characters in atlas

# ── helpers ────────────────────────────────────────────────────────

def load_font(font_path):
    """Load the font file."""
    if not os.path.exists(font_path):
        print(f"ERROR: Font not found: {font_path}")
        sys.exit(1)
    return ImageFont.truetype(font_path, CHAR_RENDER_SIZE)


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
    """Pack multiple characters into a single atlas image.

    Returns: (Image, char_positions) where char_positions is a dict
             mapping character → (row, col) in the atlas grid.
    """
    char_images = []  # (char, sdf_array) pairs

    for char in char_list:
        binary_arr = char_to_binary(char, font)
        if binary_arr is None:
            continue

        sdf = compute_sdf(binary_arr)
        char_images.append((char, sdf))

    if not char_images:
        return None, {}

    # Calculate atlas layout
    max_char_w = max(sdf.shape[1] for _, sdf in char_images)
    max_char_h = max(sdf.shape[0] for _, sdf in char_images)

    # Grid layout: fit as many chars as possible
    cols = min(16, ATLAS_SIZE // (max_char_w + CHAR_PADDING))
    rows = (len(char_images) + cols - 1) // cols

    atlas_w = min(cols * (max_char_w + CHAR_PADDING), ATLAS_SIZE)
    atlas_h = min(rows * (max_char_h + CHAR_PADDING), ATLAS_SIZE)

    # Create atlas and track positions
    atlas = np.zeros((atlas_h, atlas_w), dtype=np.uint8)
    char_positions = {}  # char → (row, col)

    for i, (char, sdf) in enumerate(char_images):
        row = i // cols
        col = i % cols

        x = col * (max_char_w + CHAR_PADDING)
        y = row * (max_char_h + CHAR_PADDING)

        # Copy SDF data into atlas
        sh, sw = sdf.shape
        atlas[y:y+sh, x:x+sw] = sdf

        char_positions[char] = (row, col)

    return Image.fromarray(atlas, mode="L"), char_positions


def extract_chars_from_states(states_dir):
    """Extract all unique Chinese characters from state JSON files."""
    all_chars = set()

    if not os.path.exists(states_dir):
        print(f"ERROR: States directory not found: {states_dir}")
        sys.exit(1)

    for sf in sorted(os.listdir(states_dir)):
        if not sf.endswith('.json'):
            continue

        path = os.path.join(states_dir, sf)
        with open(path) as f:
            data = json.load(f)

        nodes = data.get('nodes', [])
        for node in nodes:
            text = node.get('text')
            if text and isinstance(text, dict):
                raw = text.get('raw', '') or ''
                # Extract all CJK characters (U+4E00-U+9FFF)
                for ch in raw:
                    cp = ord(ch)
                    if 0x4E00 <= cp <= 0x9FFF:  # CJK Unified Ideographs
                        all_chars.add(ch)

    return sorted(all_chars, key=ord)


def generate_sdf_atlases(states_dir, output_dir, font_path):
    """Generate SDF atlases for all Chinese characters found in state files."""
    print("=== Building SDF Atlases ===")

    # Extract characters from state files
    all_chars = extract_chars_from_states(states_dir)
    print(f"Total unique Chinese characters: {len(all_chars)}")

    if not all_chars:
        print("No Chinese characters found in state files. Nothing to generate.")
        return

    # Group by 10-char Unicode range (matching game's SDF atlas structure)
    groups = {}
    for ch in all_chars:
        cp = ord(ch)
        # Group by 10-char range (like the game's SDF atlas structure)
        group_key = (cp // 10) * 10
        if group_key not in groups:
            groups[group_key] = []
        groups[group_key].append(ch)

    print(f"Character groups (10-char ranges): {len(groups)}")

    # Load font
    font = load_font(font_path)
    os.makedirs(output_dir, exist_ok=True)

    # Initialize character mapping with precise positions structure
    char_mapping = {
        'total': len(all_chars),
        'groups': {str(k): v for k, v in groups.items()},
        'positions': {}  # Will be populated during atlas generation
    }

    total_chars = 0
    atlases_generated = 0

    for start in sorted(groups.keys()):
        chars = groups[start]
        atlas_name = f'RPG_CN_SDF_Char_{start}_Atlas.png'
        output_path = os.path.join(output_dir, atlas_name)

        print(f"\nGenerating {atlas_name} (U+{start:04X}-U+{start+len(chars)-1}:04X) "
              f"[{len(chars)} chars]...")

        # Generate atlas (now returns char_positions too)
        result = pack_characters_into_atlas(chars, font)
        atlas_img = result[0]

        if atlas_img is None:
            print(f"  SKIPPED (no valid characters in font)")
            continue

        atlas_img.save(output_path)
        size = os.path.getsize(output_path)
        print(f"  Saved: {output_path} ({size/1024:.1f}KB)")
        total_chars += len(chars)
        atlases_generated += 1

        # Store precise (row, col) positions for each character
        char_positions = result[1]  # dict: char → (row, col)

        if 'positions' not in char_mapping:
            char_mapping['positions'] = {}
        char_mapping['positions'][str(start)] = {
            str(ord(ch)): list(pos) for ch, pos in char_positions.items()
        }

    print(f"\n=== Summary ===")
    print(f"Total characters packed: {total_chars}")
    print(f"Atlases generated: {atlases_generated}/{len(groups)}")

    mapping_path = os.path.join(output_dir, 'sdf_char_mapping.json')
    with open(mapping_path, 'w', encoding='utf-8') as f:
        json.dump(char_mapping, f, ensure_ascii=False, indent=2)

    print(f"Character mapping saved to: {mapping_path}")


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="Build SDF atlases from state file characters")
    parser.add_argument("--output", default=DEFAULT_OUTPUT_DIR, help="Output directory")
    parser.add_argument("--font", default=DEFAULT_FONT_PATH, help="Font file path")
    parser.add_argument("--states-dir", default="assets/data/states", help="States directory")

    args = parser.parse_args()

    generate_sdf_atlases(args.states_dir, args.output, args.font)
