/// transitions —— M4 交互层状态机（T-M4-01）。
///
/// 定义 10 个状态 + 21 条边（手册 §6.2）。
/// 使用方式：`Transitions.canTransition(from, to)` 检查合法性。

class Transition {
  final String from;
  final String event;
  final String to;

  const Transition({required this.from, required this.event, required this.to});
}

class Transitions {
  static const List<Transition> edges = <Transition>[
    Transition(from: 'entrance', event: 'click:book', to: 'catalog'),
    Transition(from: 'catalog', event: 'click:item', to: 'bookletCover'),
    Transition(from: 'catalog', event: 'esc', to: 'entrance'),
    Transition(from: 'catalog', event: 'click:star', to: 'star'),
    Transition(from: 'bookletCover', event: 'click:page', to: 'bookletPage'),
    Transition(from: 'bookletCover', event: 'esc', to: 'catalog'),
    Transition(from: 'bookletPage', event: 'click:cover', to: 'bookletCover'),
    Transition(from: 'bookletPage', event: 'esc', to: 'catalog'),
    Transition(from: 'star', event: 'click:back', to: 'catalog'),
    Transition(from: 'talk', event: 'click:back', to: 'catalog'),
    Transition(from: 'wikiDialog', event: 'click:back', to: 'catalog'),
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
}
