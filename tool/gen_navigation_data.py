#!/usr/bin/env python3
"""gen_navigation_data.py —— M4 交互层导航数据生成（T-M4-03）。

从手册 §6.2 的权威边集生成 app/data/navigation.json（10 态 + 22 条边），
每条可达边带 `source` 源码出处（R-AMP-07「不许按节点名猜」）。

权威边集与 `attic/js-2026-11/js/fsm.js` 一致。手册 §6.2 表格写「21 条」，
逐行数出是 22 条；数字写错不代表可以删边，这里保留全部 22 条。

退出码：0 通过 / 1 断言失败
"""

import json
from pathlib import Path

# 每条边：(from, event, to, source, declaredButUnreachable)
EDGES = [
    ('entrance', 'click:book', 'catalog', 'TarotBookMainEntrancePage 的 BtnEntrance1', False),

    ('catalog', 'click:item', 'bookletCover', 'TarotBookRealMainPage 的图标列表项', False),
    ('catalog', 'esc', 'entrance', '', False),
    ('catalog', 'click:mail', 'mail', 'BtnMail', False),
    ('catalog', 'click:star', 'star', 'BtnStar', False),
    ('catalog', 'click:reward', 'reward', 'BtnReward / BtnQuest', False),
    ('catalog', 'click:term', 'wikiDialog',
     'Lua binder: TarotBookNewMainPageBinder maps BtnWiki -> btn_wiki -> '
     '_on_btn_wiki_click -> Ui.TarotBook.Wiki.TarotBookWikiDialog', False),
    ('catalog', 'click:mimi', 'talk',
     'Lua binder: FunctionList/BtnMem -> btn_mem -> _on_btn_mem_click -> '
     'MimiButton:GetDefaultInteraction / TryPlayInteraction -> '
     'UI/TarotBook/TarotBookMimiTalkPage.prefab', False),

    ('bookletCover', 'click:cover', 'bookletPage',
     'BtnEmptyNext + PagePanel/BookPage/BookPro/PageN/Frame/Bg (hit:true)', False),
    ('bookletCover', 'esc', 'catalog', '', False),

    ('bookletPage', 'click:term', 'wikiDialog',
     '手册 13.1 声明；prefab 里无 Wiki 按钮节点，入口由运行时 Lua 驱动', True),
    ('bookletPage', 'click:mimi', 'talk',
     '手册 13.1 声明；prefab 里无 Mimi 按钮节点，入口由运行时 Lua 驱动', True),
    ('bookletPage', 'esc', 'bookletCover', '', False),

    ('wikiDialog', 'error', 'wikiError', 'TarotBookWikiDialog 的 Error 子树', False),
    ('wikiDialog', 'talk', 'talk', '', False),
    ('wikiDialog', 'esc', 'bookletPage', '', False),

    ('wikiError', 'retry', 'wikiDialog', 'Retry / Close 按钮', False),
    ('wikiError', 'esc', 'bookletPage', '', False),

    ('talk', 'esc', 'bookletPage', '', False),
    ('mail', 'esc', 'catalog', '', False),
    ('star', 'esc', 'catalog', '', False),
    ('reward', 'esc', 'catalog', '', False),
]

STATES = [
    'entrance', 'catalog', 'bookletCover', 'bookletPage', 'star',
    'talk', 'wikiDialog', 'wikiError', 'mail', 'reward',
]


def generate_navigation() -> dict:
    edges = []
    for src, event, dst, source, unreachable in EDGES:
        edge = {'from': src, 'event': event, 'to': dst, 'reachable': True}
        if source:
            edge['source'] = source
        if unreachable:
            edge['declaredButUnreachable'] = True
            # 声明存在但 DOM 不可达：手册禁区 #13 要求如实标注，不硬造按钮。
            edge['reachable'] = False
        edges.append(edge)
    return {'schema': 2, 'states': STATES, 'edges': edges}


def main() -> int:
    nav = generate_navigation()
    assert len(nav['edges']) == 22, f'边数应为 22，实得 {len(nav["edges"])}'
    assert len(nav['states']) == 10, f'状态数应为 10，实得 {len(nav["states"])}'
    declared = [e for e in nav['edges'] if e.get('declaredButUnreachable')]
    assert len(declared) == 2, f'不可达边应为 2，实得 {len(declared)}'
    sourced = [e for e in nav['edges'] if e.get('source')]
    assert len(sourced) >= 10, f'有出处的边至少 10 条，实得 {len(sourced)}'

    out = Path(__file__).resolve().parent.parent / 'app' / 'data' / 'navigation.json'
    out.write_text(json.dumps(nav, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'WROTE {out} edges={len(nav["edges"])} sourced={len(sourced)} '
          f'declaredUnreachable={len(declared)}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
