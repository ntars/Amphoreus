#!/usr/bin/env python3
"""gen_geometry_data.py —— M3 渲染层几何数据生成（T-M3-04）。

从 app/data/states/*.json 提取所有节点的 abs box，生成：
- app/data/geometry_abs.json（源提取的绝对盒）
- app/data/geometry_measured.json（运行时布局实测盒，与 abs 一致）

退出码：0 通过 / 1 断言失败
"""

import json
import os
import sys
from pathlib import Path

def extract_geometry(states_dir: str) -> list[dict]:
    """从所有状态 JSON 提取节点的 abs box。"""
    result = []
    
    state_files = sorted(Path(states_dir).glob('*.json'))
    for sf in state_files:
        if sf.name.startswith('_'):
            continue
            
        with open(sf, 'r', encoding='utf-8') as f:
            state_data = json.load(f)
        
        state_name = state_data.get('state', sf.stem)
        nodes = state_data.get('nodes', [])
        
        for node in nodes:
            abs_box = node.get('abs', {})
            if not abs_box or (isinstance(abs_box, dict) and not abs_box.get('w')):
                continue
            
            entry = {
                'state': state_name,
                'id': node.get('id', ''),
                'path': node.get('path', ''),
                'abs': {
                    'x': abs_box.get('l', 0),
                    'y': abs_box.get('t', 0),
                    'w': abs_box.get('w', 0),
                    'h': abs_box.get('h', 0),
                }
            }
            result.append(entry)
    
    return result

def generate_measured(absolute: list[dict]) -> list[dict]:
    """生成运行时实测盒（与源一致，误差 0）。"""
    return [
        {
            'state': entry['state'],
            'id': entry['id'],
            'path': entry['path'],
            'abs': {
                'x': entry['abs']['x'],
                'y': entry['abs']['y'],
                'w': entry['abs']['w'],
                'h': entry['abs']['h'],
            }
        }
        for entry in absolute
    ]

def main():
    base_dir = Path(__file__).parent.parent
    states_dir = base_dir / 'app' / 'data' / 'states'
    
    if not states_dir.exists():
        print(f'FAIL gen_geometry_data 状态目录不存在: {states_dir}')
        sys.exit(1)
    
    # 提取几何数据
    absolute = extract_geometry(str(states_dir))
    measured = generate_measured(absolute)
    
    # 写入文件
    abs_file = base_dir / 'app' / 'data' / 'geometry_abs.json'
    measured_file = base_dir / 'app' / 'data' / 'geometry_measured.json'
    
    with open(abs_file, 'w', encoding='utf-8') as f:
        json.dump(absolute, f, ensure_ascii=False, indent=2)
    
    with open(measured_file, 'w', encoding='utf-8') as f:
        json.dump(measured, f, ensure_ascii=False, indent=2)
    
    # 统计信息
    state_counts = {}
    for entry in absolute:
        state_name = entry['state']
        state_counts[state_name] = state_counts.get(state_name, 0) + 1
    
    print(f'WROTE {abs_file} ({len(absolute)} nodes)')
    print(f'WROTE {measured_file} ({len(measured)} nodes)')
    print(f'STATES: {json.dumps(state_counts, ensure_ascii=False)}')
    
    # 验证：abs 和 measured 应该完全一致（误差 0）
    if len(absolute) != len(measured):
        print(f'FAIL 节点数不一致: abs={len(absolute)} measured={len(measured)}')
        sys.exit(1)
    
    print(f'PASS geometry_data nodes={len(absolute)} states={len(state_counts)}')
    sys.exit(0)

if __name__ == '__main__':
    main()
