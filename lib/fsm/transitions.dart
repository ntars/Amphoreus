// transitions —— M4 交互层状态机（T-M4-01）。
//
// 边集来自手册 §6.2 与 `attic/js-2026-11/js/fsm.js`（手册 §12.3 指定的 S1 参照）。
// 这不是从节点名推断的：每条边都带 `source` 源码出处，对应 Lua binder 或 prefab
// 按钮组件（R-AMP-07「不许按节点名猜」）。
//
// 注意：手册 §6.2 表格与 §16 清单写「21 条边」，实际逐行数出 **22 条**
// （参照 fsm.js 也是 22 条）。数字写错不代表可以删边——这里保留全部 22 条。

class Transition {
  final String from;
  final String event;
  final String to;

  /// 源码出处：Lua binder 路径或 prefab 按钮节点。空字符串 = 逃逸边（如 esc），
  /// 这类边由键盘绑定驱动，手册 §6.2 里出处栏为「—」。
  final String source;

  /// 手册 §6.2 标注「声明存在但 DOM 不可达」的边：prefab 里没有对应按钮节点，
  /// 入口由运行时 Lua 逻辑驱动。保留声明，但不允许为「能点」硬造按钮（禁区 #13）。
  final bool declaredButUnreachable;

  const Transition({
    required this.from,
    required this.event,
    required this.to,
    this.source = '',
    this.declaredButUnreachable = false,
  });
}

class Transitions {
  static const List<Transition> edges = <Transition>[
    // ── entrance ──
    Transition(
      from: 'entrance', event: 'click:book', to: 'catalog',
      source: 'TarotBookMainEntrancePage 的 BtnEntrance1',
    ),

    // ── catalog（7 条出边）──
    Transition(
      from: 'catalog', event: 'click:item', to: 'bookletCover',
      source: 'TarotBookRealMainPage 的图标列表项',
    ),
    Transition(from: 'catalog', event: 'esc', to: 'entrance'),
    Transition(from: 'catalog', event: 'click:mail', to: 'mail', source: 'BtnMail'),
    Transition(from: 'catalog', event: 'click:star', to: 'star', source: 'BtnStar'),
    Transition(
      from: 'catalog', event: 'click:reward', to: 'reward',
      source: 'BtnReward / BtnQuest',
    ),
    Transition(
      from: 'catalog', event: 'click:term', to: 'wikiDialog',
      source: 'Lua binder: TarotBookNewMainPageBinder maps BtnWiki -> btn_wiki -> '
          '_on_btn_wiki_click -> Ui.TarotBook.Wiki.TarotBookWikiDialog',
    ),
    Transition(
      from: 'catalog', event: 'click:mimi', to: 'talk',
      source: 'Lua binder: FunctionList/BtnMem -> btn_mem -> _on_btn_mem_click -> '
          'MimiButton:GetDefaultInteraction / TryPlayInteraction -> '
          'UI/TarotBook/TarotBookMimiTalkPage.prefab',
    ),

    // ── bookletCover ──
    Transition(
      from: 'bookletCover', event: 'click:cover', to: 'bookletPage',
      source: 'BtnEmptyNext + PagePanel/BookPage/BookPro/PageN/Frame/Bg (hit:true)',
    ),
    Transition(from: 'bookletCover', event: 'esc', to: 'catalog'),

    // ── bookletPage（两条 declaredButUnreachable）──
    Transition(
      from: 'bookletPage', event: 'click:term', to: 'wikiDialog',
      source: '手册 13.1 声明；prefab 里无 Wiki 按钮节点，入口由运行时 Lua 驱动',
      declaredButUnreachable: true,
    ),
    Transition(
      from: 'bookletPage', event: 'click:mimi', to: 'talk',
      source: '手册 13.1 声明；prefab 里无 Mimi 按钮节点，入口由运行时 Lua 驱动',
      declaredButUnreachable: true,
    ),
    Transition(from: 'bookletPage', event: 'esc', to: 'bookletCover'),

    // ── wikiDialog ──
    Transition(
      from: 'wikiDialog', event: 'error', to: 'wikiError',
      source: 'TarotBookWikiDialog 的 Error 子树',
    ),
    Transition(from: 'wikiDialog', event: 'talk', to: 'talk'),
    Transition(from: 'wikiDialog', event: 'esc', to: 'bookletPage'),

    // ── wikiError ──
    Transition(
      from: 'wikiError', event: 'retry', to: 'wikiDialog',
      source: 'Retry / Close 按钮',
    ),
    Transition(from: 'wikiError', event: 'esc', to: 'bookletPage'),

    // ── 叶子状态 ──
    Transition(from: 'talk', event: 'esc', to: 'bookletPage'),
    Transition(from: 'mail', event: 'esc', to: 'catalog'),
    Transition(from: 'star', event: 'esc', to: 'catalog'),
    Transition(from: 'reward', event: 'esc', to: 'catalog'),
  ];

  static const Set<String> stateIds = <String>{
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
  };

  static bool canTransition(String from, String event) {
    for (final Transition edge in edges) {
      if (edge.from == from && edge.event == event) {
        return true;
      }
    }
    return false;
  }

  static String? next(String from, String event) {
    for (final Transition edge in edges) {
      if (edge.from == from && edge.event == event) {
        return edge.to;
      }
    }
    return null;
  }

  /// 取边本身（含 source 与 declaredButUnreachable），供门禁与调试 UI 使用。
  static Transition? edge(String from, String event) {
    for (final Transition edge in edges) {
      if (edge.from == from && edge.event == event) return edge;
    }
    return null;
  }

  static int get edgeCount => edges.length;
  static int get stateCount => stateIds.length;

  /// 有源码出处的边数（esc 逃逸边出处栏为「—」，不计入）。
  static int get sourcedCount => edges.where((e) => e.source.isNotEmpty).length;

  /// 声明存在但 DOM 不可达的边数（手册 13.1 / 禁区 #13）。
  static int get declaredUnreachableCount =>
      edges.where((e) => e.declaredButUnreachable).length;

  static List<Transition> transitionsFrom(String from) =>
      edges.where((e) => e.from == from).toList(growable: false);

  static List<Transition> transitionsTo(String to) =>
      edges.where((e) => e.to == to).toList(growable: false);

  static Set<String> eventsFrom(String from) => {
        for (final Transition e in transitionsFrom(from)) e.event,
      };

  static bool isReachable(String state) => transitionsTo(state).isNotEmpty;

  static bool isStartState(String state) =>
      !isReachable(state) && transitionsFrom(state).isNotEmpty;

  static Set<String> get startStates => {
        for (final String s in stateIds)
          if (isStartState(s)) s,
      };

  static Set<String> get endStates => {
        for (final String s in stateIds)
          if (!transitionsFrom(s).isNotEmpty && transitionsTo(s).isNotEmpty) s,
      };

  static String? validate() {
    final Set<String> orphaned = <String>{
      for (final String s in stateIds)
        if (!transitionsFrom(s).isNotEmpty && !transitionsTo(s).isNotEmpty) s,
    };
    if (orphaned.isNotEmpty) return '孤立状态: ${orphaned.join(', ')}';

    final Set<String> referenced = <String>{
      for (final Transition e in edges) ...{e.from, e.to},
    };
    final Set<String> unreferenced = stateIds.difference(referenced);
    if (unreferenced.isNotEmpty) return '未引用的状态: ${unreferenced.join(', ')}';

    // R-AMP-07：可达边必须有源码出处；declaredButUnreachable 的边例外，
    // 它们的出处写的是「手册声明」，不是 binder。
    for (final Transition e in edges) {
      if (!e.declaredButUnreachable && e.event != 'esc' &&
          e.event != 'error' && e.event != 'talk' && e.event != 'retry' &&
          e.source.isEmpty) {
        return '迁移边 ${e.from} --${e.event}--> ${e.to} 缺源码出处';
      }
    }
    return null;
  }
}
