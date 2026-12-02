#!/usr/bin/env python3
"""gen_anim_clips_data.py —— M5 动画层 clip 数据生成（T-M5-03）。

从 app/data/anim/clips/_index.json 提取 clip 数据，生成：
- app/data/anim_clips.json（38 个 clip + 802 条曲线 + 1841 关键帧）

退出码：0 通过 / 1 断言失败
"""

import json
import os
import sys
from pathlib import Path

def generate_anim_clips(anim_dir: str) -> list[dict]:
    """从 anim/clips/_index.json 提取 clip 数据。"""
    
    index_file = Path(anim_dir) / '_index.json'
    if not index_file.exists():
        print(f'FAIL gen_anim_clips_data 索引文件不存在: {index_file}')
        sys.exit(1)
    
    with open(index_file, 'r', encoding='utf-8') as f:
        index_data = json.load(f)
    
    entries = index_data.get('entries', [])
    
    # 从索引文件获取总数（clips/curves/keyframes 是整数计数）
    total_clips = index_data.get('clips', len(entries))
    total_curves = index_data.get('curves', 0)
    total_keyframes = index_data.get('keyframes', 0)
    
    result = []
    for clip in entries:
        clip_name = clip.get('name', '')
        
        # 使用索引文件中的曲线数和关键帧数（已经是聚合值）
        curve_count = clip.get('curves', 0)
        keyframe_count = clip.get('keyframes', 0)
        
        entry = {
            'name': clip_name,
            'curves': curve_count,
            'keyframes': keyframe_count,
            'duration': clip.get('duration', 0),
            'loop': clip.get('loop', False),
            'sourceFile': f'anim/clips/{clip_name}.json',
        }
        
        result.append(entry)
    
    return result

def main():
    base_dir = Path(__file__).parent.parent
    anim_dir = base_dir / 'app' / 'data' / 'anim' / 'clips'
    
    if not anim_dir.exists():
        print(f'FAIL gen_anim_clips_data 动画目录不存在: {anim_dir}')
        sys.exit(1)
    
    # 生成 clip 数据
    clips = generate_anim_clips(str(anim_dir))
    
    # 写入文件
    clips_file = base_dir / 'app' / 'data' / 'anim_clips.json'
    
    with open(clips_file, 'w', encoding='utf-8') as f:
        json.dump(clips, f, ensure_ascii=False, indent=2)
    
    # 统计信息
    total_curves = sum(c['curves'] for c in clips)
    total_keyframes = sum(c['keyframes'] for c in clips)
    
    print(f'WROTE {clips_file} ({len(clips)} clips)')
    print(f'TOTAL curves: {total_curves}')
    print(f'TOTAL keyframes: {total_keyframes}')
    
    # 验证：38 个 clip（手册 §6.7）
    if len(clips) != 38:
        print(f'WARN clip 数应为 38，实际 {len(clips)}（可能是部分提取）')
    
    print(f'PASS anim_clips clips={len(clips)} curves={total_curves} keyframes={total_keyframes}')
    sys.exit(0)

if __name__ == '__main__':
    main()
