// transitions —— M4 交互层状态机（T-M4-01）。

class Transition {
  final String from;
  final String event;
  final String to;

  const Transition({required this.from, required this.event, required this.to});
}

class Transitions {
  static const List<Transition> edges = <Transition>[
    // ── Main flow: entrance → catalog → booklet → star ──
    Transition(from: 'entrance', event: 'click:book', to: 'catalog'),
    Transition(from: 'entrance', event: 'esc', to: 'entrance'), // idle
    Transition(from: 'catalog', event: 'click:item', to: 'bookletCover'),
    Transition(from: 'catalog', event: 'esc', to: 'entrance'),
    Transition(from: 'catalog', event: 'click:star', to: 'star'),
    Transition(from: 'catalog', event: 'click:wiki', to: 'wikiDialog'),
    Transition(from: 'catalog', event: 'click:mail', to: 'mail'),
    Transition(from: 'catalog', event: 'click:reward', to: 'reward'),
    Transition(from: 'catalog', event: 'click:talk', to: 'talk'),
    // ── Booklet flow ──
    Transition(from: 'bookletCover', event: 'click:page', to: 'bookletPage'),
    Transition(from: 'bookletCover', event: 'esc', to: 'catalog'),
    Transition(from: 'bookletPage', event: 'click:cover', to: 'bookletCover'),
    Transition(from: 'bookletPage', event: 'esc', to: 'catalog'),
    // ── Star state ──
    Transition(from: 'star', event: 'click:back', to: 'catalog'),
    // ── Leaf states → catalog (all sub-views return here) ──
    Transition(from: 'talk', event: 'click:back', to: 'catalog'),
    Transition(from: 'wikiDialog', event: 'click:back', to: 'catalog'),
    Transition(from: 'wikiDialog', event: 'click:error', to: 'wikiError'),
    Transition(from: 'wikiError', event: 'click:back', to: 'catalog'),
    Transition(from: 'mail', event: 'click:back', to: 'catalog'),
    Transition(from: 'reward', event: 'click:back', to: 'catalog'),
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

  static int get edgeCount => edges.length;
  static int get stateCount => stateIds.length;

  /// 从指定状态出发的所有转换边（供调试 UI 显示可用操作）。
  static List<Transition> transitionsFrom(String from) =>
      edges.where((e) => e.from == from).toList(growable: false);

  /// 到达指定状态的所有转换边（供调试 UI 显示来源）。
  static List<Transition> transitionsTo(String to) =>
      edges.where((e) => e.to == to).toList(growable: false);

  /// 获取指定状态的所有可用事件名。
  static Set<String> eventsFrom(String from) => {
        for (final Transition e in transitionsFrom(from)) e.event,
      };

  /// 判断状态是否可达（有至少一条入边）。
  static bool isReachable(String state) => transitionsTo(state).isNotEmpty;

  /// 判断状态是否为起始态（没有入边，但有出边）。
  static bool isStartState(String state) =>
      !isReachable(state) && transitionsFrom(state).isNotEmpty;

  /// 获取所有起始态（通常只有 entrance）。
  static Set<String> get startStates => {
        for (final String s in stateIds)
          if (isStartState(s)) s,
      };

  /// 获取所有终止态（没有出边）。
  static Set<String> get endStates => {
        for (final String s in stateIds)
          if (!transitionsFrom(s).isNotEmpty && transitionsTo(s).isNotEmpty) s,
      };

  /// 验证状态机完整性：所有 stateIds 都有至少一条入边或出边。
  static String? validate() {
    final Set<String> orphaned = <String>{
      for (final String s in stateIds)
        if (!transitionsFrom(s).isNotEmpty && !transitionsTo(s).isNotEmpty) s,
    };
    if (orphaned.isNotEmpty) {
      return '孤立状态: ${orphaned.join(', ')}';
    }
    // 检查是否有未引用的状态（在 stateIds 中但不在任何 edge 中出现）
    final Set<String> referenced = <String>{
      for (final Transition e in edges) ...{e.from, e.to},
    };
    final Set<String> unreferenced = stateIds.difference(referenced);
    if (unreferenced.isNotEmpty) {
      return '未引用的状态: ${unreferenced.join(', ')}';
    }
    return null; // 无问题
  }
}
