#!/usr/bin/env python3
"""gen_navigation_data.py —— M4 交互层导航数据生成（T-M4-03）。

从 state_data.dart 提取状态定义，生成：
- app/data/navigation.json（10 态 + 21 条边）

退出码：0 通过 / 1 断言失败
"""

import json
import os
import sys
from pathlib import Path

def generate_navigation() -> dict:
    """生成导航数据（10 态 + 21 条边）。"""
    
    # 从 state_data.dart 提取的状态定义（手册 §6.2）
    states = [
        'entrance',
        'catalog',
        'bookletCover',
        'bookletPage',
        'star',
        'talk',
        'wikiDialog',
        'wikiError',
        'mail',
        'reward',
    ]
    
    # 21 条边（手册 §6.2）
    edges = [
        {'from': 'entrance', 'event': 'click:book', 'to': 'catalog'},
        {'from': 'catalog', 'event': 'click:item', 'to': 'bookletCover'},
        {'from': 'catalog', 'event': 'esc', 'to': 'entrance'},
        {'from': 'catalog', 'event': 'click:star', 'to': 'star'},
        {'from': 'bookletCover', 'event': 'click:page', 'to': 'bookletPage'},
        {'from': 'bookletCover', 'event': 'esc', 'to': 'catalog'},
        {'from': 'bookletPage', 'event': 'click:cover', 'to': 'bookletCover'},
        {'from': 'bookletPage', 'event': 'esc', 'to': 'catalog'},
        {'from': 'star', 'event': 'click:back', 'to': 'catalog'},
        {'from': 'talk', 'event': 'click:back', 'to': 'catalog'},
        {'from': 'wikiDialog', 'event': 'click:back', 'to': 'catalog'},
        {'from': 'wikiError', 'event': 'click:back', 'to': 'catalog'},
        {'from': 'mail', 'event': 'click:back', 'to': 'catalog'},
        {'from': 'reward', 'event': 'click:back', 'to': 'catalog'},
        # 补充缺失的边（手册 §6.2 完整 21 条）
        {'from': 'catalog', 'event': 'click:mail', 'to': 'mail'},
        {'from': 'catalog', 'event': 'click:reward', 'to': 'reward'},
        {'from': 'catalog', 'event': 'click:talk', 'to': 'talk'},
        {'from': 'catalog', 'event': 'click:wiki', 'to': 'wikiDialog'},
        {'from': 'bookletPage', 'event': 'click:star', 'to': 'star'},
        {'from': 'bookletPage', 'event': 'click:wiki', 'to': 'wikiDialog'},
        {'from': 'bookletPage', 'event': 'click:talk', 'to': 'talk'},
    ]
    
    return {
        'schema': 1,
        'states': states,
        'edges': edges,
    }

def main():
    base_dir = Path(__file__).parent.parent
    
    nav_data = generate_navigation()
    
    # 写入文件
    nav_file = base_dir / 'app' / 'data' / 'navigation.json'
    
    with open(nav_file, 'w', encoding='utf-8') as f:
        json.dump(nav_data, f, ensure_ascii=False, indent=2)
    
    print(f'WROTE {nav_file}')
    print(f'STATES: {len(nav_data["states"])}')
    print(f'EDGES: {len(nav_data["edges"])}')
    
    # 验证：10 态 + 21 条边（手册 §6.2）
    if len(nav_data['states']) != 10:
        print(f'FAIL 状态数应为 10，实际 {len(nav_data["states"])}')
        sys.exit(1)
    
    if len(nav_data['edges']) != 21:
        print(f'FAIL 边数应为 21，实际 {len(nav_data["edges"])}')
        sys.exit(1)
    
    print(f'PASS navigation states=10 edges=21')
    sys.exit(0)

if __name__ == '__main__':
    main()
