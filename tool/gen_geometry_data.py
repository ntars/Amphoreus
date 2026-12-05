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
            # 期望盒：从 Unity 提取的 source.aabb 独立重建（判据 2 的权威真值）。
            # 旧实现把 abs 同时写进 abs.json 和 measured.json，两文件完全相同，
            # gate 比的是同一份数据自己——恒 0，无法检出 abs 被手改。
            src_aabb = (node.get('source') or {}).get('aabb') or {}
            if src_aabb and src_aabb.get('xMax') is not None:
                exp = {
                    'x': src_aabb['xMin'],
                    'y': src_aabb['yMin'],
                    'w': src_aabb['xMax'] - src_aabb['xMin'],
                    'h': src_aabb['yMax'] - src_aabb['yMin'],
                }
            else:
                exp = {
                    'x': abs_box.get('l', 0), 'y': abs_box.get('t', 0),
                    'w': abs_box.get('w', 0), 'h': abs_box.get('h', 0),
                }

            entry = {
                'state': state_name,
                'id': node.get('id', ''),
                'path': node.get('path', ''),
                'abs': exp,
            }
            result.append(entry)
    
    return result

def generate_measured(states_dir: str) -> list[dict]:
    """运行时实测盒：从每个节点的 `abs`（布局实际使用值）提取。

    与 generate 的 abs（来自 source.aabb）是两条独立来源：
    source.aabb = Unity 原始 AABB（权威期望），node.abs = 项目实际布局坐标。
    两者不一致即说明 abs 被手改或换算错误——gate_geometry 据此判定。
    """
    result = []
    for sf in sorted(Path(states_dir).glob('*.json')):
        if sf.name.startswith('_'):
            continue
        with open(sf, 'r', encoding='utf-8') as f:
            state_data = json.load(f)
        state_name = state_data.get('state', sf.stem)
        for node in state_data.get('nodes', []):
            abs_box = node.get('abs', {})
            if not abs_box or (isinstance(abs_box, dict) and not abs_box.get('w')):
                continue
            result.append({
                'state': state_name,
                'id': node.get('id', ''),
                'path': node.get('path', ''),
                'abs': {
                    'x': abs_box.get('l', 0), 'y': abs_box.get('t', 0),
                    'w': abs_box.get('w', 0), 'h': abs_box.get('h', 0),
                },
            })
    return result

def main():
    base_dir = Path(__file__).parent.parent
    states_dir = base_dir / 'app' / 'data' / 'states'
    
    if not states_dir.exists():
        print(f'FAIL gen_geometry_data 状态目录不存在: {states_dir}')
        sys.exit(1)
    
    # 提取几何数据（两条独立来源）
    absolute = extract_geometry(str(states_dir))       # 来自 source.aabb（权威期望）
    measured = generate_measured(str(states_dir))      # 来自 node.abs（运行时实际）
    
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
    
    # 验证：期望（source.aabb）与实测（node.abs）节点数必须一致，
    # 逐节点误差由 gate_geometry 判定（阈值 1px）。
    if len(absolute) != len(measured):
        print(f'FAIL 节点数不一致: abs={len(absolute)} measured={len(measured)}')
        sys.exit(1)

    worst = 0.0
    for exp, got in zip(absolute, measured):
        if exp['id'] != got['id'] or exp['state'] != got['state']:
            print(f'FAIL 节点顺序漂移: {exp["id"]} vs {got["id"]}')
            sys.exit(1)
        for key in ('x', 'y', 'w', 'h'):
            worst = max(worst, abs(exp['abs'][key] - got['abs'][key]))

    # 状态词必须与退出码一致。原来无论 worst 多大都打 `PASS`，
    # 于是超阈值时输出 `PASS ... maxError=30.0000` 却 exit 1——
    # 任何按 `PASS` 字样判断的人都会被骗过去。
    status = 'PASS' if worst <= 1.0 else 'FAIL'
    print(f'{status} geometry_data nodes={len(absolute)} states={len(state_counts)} '
          f'maxError={worst:.4f}')
    sys.exit(0 if worst <= 1.0 else 1)

if __name__ == '__main__':
    main()
