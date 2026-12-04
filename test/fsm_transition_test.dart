import 'package:amphoreus/fsm/transitions.dart';
import 'package:flutter_test/flutter_test.dart';

/// FSM 转换完整性测试（手册 T-M4-01）。
void main() {
  test('状态数 = 10，边数 = 20', () {
    expect(Transitions.stateCount, 10);
    expect(Transitions.edgeCount, 20);
  });

  test('所有 stateIds 都在至少一条边中出现', () {
    final Set<String> referenced = <String>{
      for (final Transition e in Transitions.edges) ...{e.from, e.to},
    };
    expect(Transitions.stateIds.difference(referenced), isEmpty,
        reason: '以下状态未在任何边中出现：${Transitions.stateIds.difference(referenced)}');
  });

  test('所有边都可达（从 entrance 出发可到达所有状态）', () {
    final Set<String> visited = <String>{'entrance'};
    final List<String> queue = <String>['entrance'];

    while (queue.isNotEmpty) {
      final String current = queue.removeAt(0);
      for (final Transition edge in Transitions.transitionsFrom(current)) {
        if (!visited.contains(edge.to)) {
          visited.add(edge.to);
          queue.add(edge.to);
        }
      }
    }

    expect(visited, Transitions.stateIds,
        reason: '以下状态不可达：${Transitions.stateIds.difference(visited)}');
  });

  test('每个状态都有有效的转换（无死锁）', () {
    for (final String state in Transitions.stateIds) {
      final List<Transition> outgoing = Transitions.transitionsFrom(state);
      expect(outgoing.isNotEmpty, isTrue,
          reason: '$state 没有出边，会导致死锁');
    }
  });

  test('所有子视图（talk/wikiDialog/wikiError/mail/reward）都返回 catalog', () {
    const List<String> subViews = <String>[
      'talk',
      'wikiDialog',
      'wikiError',
      'mail',
      'reward',
    ];

    for (final String subView in subViews) {
      final List<Transition> outgoing = Transitions.transitionsFrom(subView);
      final Transition backEdge = outgoing.firstWhere(
        (e) => e.event == 'click:back',
        orElse: () => throw StateError('$subView 没有 click:back 转换'),
      );
      expect(backEdge.to, 'catalog', reason: '$subView 的 click:back 不返回 catalog');
    }
  });

  test('entrance 的 esc 转换到自身（idle）', () {
    final Transition entranceEsc = Transitions.edges.firstWhere(
      (e) => e.from == 'entrance' && e.event == 'esc',
      orElse: () => throw StateError('entrance 的 esc 转换缺失'),
    );
    expect(entranceEsc.to, 'entrance', reason: 'entrance 的 esc 应回到自身');
  });

  test('catalog 到所有子视图的转换都存在', () {
    const List<String> subViews = <String>[
      'talk',
      'wikiDialog',
      'mail',
      'reward',
    ];

    for (final String subView in subViews) {
      final Transition transition = Transitions.edges.firstWhere(
        (e) => e.from == 'catalog' && e.to == subView,
        orElse: () => throw StateError('catalog 到 $subView 的转换缺失'),
      );
      expect(transition.event, isNotNull);
    }
  });

  test('catalog 有 7 条出边（click:item, esc, click:star, click:wiki, click:mail, click:reward, click:talk）', () {
    final List<Transition> catalogOut = Transitions.transitionsFrom('catalog');
    expect(catalogOut.length, 7);

    const Set<String> expectedEvents = <String>{
      'click:item',
      'esc',
      'click:star',
      'click:wiki',
      'click:mail',
      'click:reward',
      'click:talk',
    };

    final Set<String> actualEvents = <String>{
      for (final Transition e in catalogOut) e.event,
    };

    expect(actualEvents, expectedEvents);
  });

  test('bookletCover ↔ bookletPage 双向转换', () {
    final Transition coverToPage = Transitions.edges.firstWhere(
      (e) => e.from == 'bookletCover' && e.to == 'bookletPage',
      orElse: () => throw StateError('bookletCover 到 bookletPage 的转换缺失'),
    );
    expect(coverToPage.event, 'click:page');

    final Transition pageToCover = Transitions.edges.firstWhere(
      (e) => e.from == 'bookletPage' && e.to == 'bookletCover',
      orElse: () => throw StateError('bookletPage 到 bookletCover 的转换缺失'),
    );
    expect(pageToCover.event, 'click:cover');
  });

  test('star 状态返回 catalog', () {
    final Transition starToCatalog = Transitions.edges.firstWhere(
      (e) => e.from == 'star' && e.to == 'catalog',
      orElse: () => throw StateError('star 到 catalog 的转换缺失'),
    );
    expect(starToCatalog.event, 'click:back');
  });

  test('catalog 的 esc 转换到 entrance（不是 catalog）', () {
    final Transition catalogEsc = Transitions.edges.firstWhere(
      (e) => e.from == 'catalog' && e.event == 'esc',
      orElse: () => throw StateError('catalog 的 esc 转换缺失'),
    );
    expect(catalogEsc.to, 'entrance', reason: 'catalog 的 esc 应返回 entrance');
  });

  test('所有非 leaf 状态都有 esc 返回 catalog（除了 entrance）', () {
    const List<String> statesWithEsc = <String>[
      'catalog',
      'bookletCover',
      'bookletPage',
    ];

    for (final String state in statesWithEsc) {
      final Transition escTransition = Transitions.edges.firstWhere(
        (e) => e.from == state && e.event == 'esc',
        orElse: () => throw StateError('$state 的 esc 转换缺失'),
      );
      // catalog 的 esc 返回 entrance，其他返回 catalog
      if (state == 'catalog') {
        expect(escTransition.to, 'entrance', reason: '$state 的 esc 应返回 entrance');
      } else {
        expect(escTransition.to, 'catalog', reason: '$state 的 esc 应返回 catalog');
      }
    }
  });

  test('validate() 无问题', () {
    final String? error = Transitions.validate();
    expect(error, isNull, reason: '状态机验证失败：$error');
  });

  test('所有状态都有入边（无真正的起始态）', () {
    // entrance 有来自自身的入边，其他状态都有从 catalog 的入边
    expect(Transitions.startStates, isEmpty,
        reason: 'entrance 有来自自身的入边，所以没有起始态');
  });

  test('endStates 为空（所有状态都有出边）', () {
    expect(Transitions.endStates, isEmpty);
  });

  test('eventsFrom(catalog) 包含所有子视图事件', () {
    final Set<String> catalogEvents = Transitions.eventsFrom('catalog');
    const List<String> expectedEvents = <String>[
      'click:item',
      'esc',
      'click:star',
      'click:wiki',
      'click:mail',
      'click:reward',
      'click:talk',
    ];

    for (final String event in expectedEvents) {
      expect(catalogEvents.contains(event), isTrue,
          reason: 'catalog 缺少事件 $event');
    }
  });

  test('transitionsTo(catalog) 包含所有子视图返回', () {
    final List<Transition> catalogIn = Transitions.transitionsTo('catalog');

    // catalog 的入边来源：entrance, bookletCover, bookletPage, star, talk, wikiDialog, wikiError, mail, reward
    const List<String> expectedSources = <String>[
      'entrance',
      'bookletCover',
      'bookletPage',
      'star',
      'talk',
      'wikiDialog',
      'wikiError',
      'mail',
      'reward',
    ];

    final Set<String> actualSources = <String>{
      for (final Transition e in catalogIn) e.from,
    };

    expect(actualSources, expectedSources.toSet(),
        reason: 'catalog 的入边来源不匹配：实际=$actualSources，期望=$expectedSources');
  });

  test('transitionsTo(entrance) 包含 catalog 和 entrance', () {
    final List<Transition> entranceIn = Transitions.transitionsTo('entrance');

    const Set<String> expectedSources = <String>{
      'catalog',
      'entrance',
    };

    final Set<String> actualSources = <String>{
      for (final Transition e in entranceIn) e.from,
    };

    expect(actualSources, expectedSources);
  });

  test('canTransition() 对已知转换返回 true', () {
    expect(Transitions.canTransition('entrance', 'click:book'), isTrue);
    expect(Transitions.canTransition('catalog', 'esc'), isTrue);
    expect(Transitions.canTransition('bookletCover', 'click:page'), isTrue);
    expect(Transitions.canTransition('star', 'click:back'), isTrue);
  });

  test('canTransition() 对未知转换返回 false', () {
    expect(Transitions.canTransition('entrance', 'click:star'), isFalse);
    expect(Transitions.canTransition('catalog', 'click:book'), isFalse);
    expect(Transitions.canTransition('star', 'esc'), isFalse);
  });

  test('next() 对已知转换返回目标状态', () {
    expect(Transitions.next('entrance', 'click:book'), 'catalog');
    expect(Transitions.next('catalog', 'esc'), 'entrance');
    expect(Transitions.next('bookletCover', 'click:page'), 'bookletPage');
    expect(Transitions.next('star', 'click:back'), 'catalog');
  });

  test('next() 对未知转换返回 null', () {
    expect(Transitions.next('entrance', 'click:star'), isNull);
    expect(Transitions.next('catalog', 'click:book'), isNull);
  });

  test('状态机验证：无孤立状态、无未引用状态', () {
    final String? error = Transitions.validate();
    expect(error, isNull);

    // 手动验证：所有 stateIds 都在至少一条边中出现
    final Set<String> referenced = <String>{
      for (final Transition e in Transitions.edges) ...{e.from, e.to},
    };
    expect(Transitions.stateIds.difference(referenced), isEmpty);

    // 所有 stateIds 都有至少一条入边或出边
    for (final String state in Transitions.stateIds) {
      expect(
        Transitions.transitionsFrom(state).isNotEmpty ||
            Transitions.transitionsTo(state).isNotEmpty,
        isTrue,
        reason: '$state 是孤立状态',
      );
    }
  });

  test('wikiDialog 有两条出边：click:back → catalog, click:error → wikiError', () {
    final List<Transition> wikiOut = Transitions.transitionsFrom('wikiDialog');
    expect(wikiOut.length, 2);

    final Set<String> actualTargets = <String>{
      for (final Transition e in wikiOut) e.to,
    };

    expect(actualTargets, <String>{'catalog', 'wikiError'});
  });

  test('所有 leaf 状态（talk/wikiDialog/wikiError/mail/reward/star）的 click:back 都返回 catalog', () {
    const List<String> leafStates = <String>[
      'talk',
      'wikiDialog',
      'wikiError',
      'mail',
      'reward',
      'star',
    ];

    for (final String state in leafStates) {
      final Transition backEdge = Transitions.edges.firstWhere(
        (e) => e.from == state && e.event == 'click:back',
        orElse: () => throw StateError('$state 没有 click:back 转换'),
      );
      expect(backEdge.to, 'catalog', reason: '$state 的 click:back 应返回 catalog');
    }
  });

  test('bookletCover/bookletPage 的 esc 都返回 catalog', () {
    final Transition coverEsc = Transitions.edges.firstWhere(
      (e) => e.from == 'bookletCover' && e.event == 'esc',
      orElse: () => throw StateError('bookletCover 的 esc 转换缺失'),
    );
    expect(coverEsc.to, 'catalog');

    final Transition pageEsc = Transitions.edges.firstWhere(
      (e) => e.from == 'bookletPage' && e.event == 'esc',
      orElse: () => throw StateError('bookletPage 的 esc 转换缺失'),
    );
    expect(pageEsc.to, 'catalog');
  });

  test('entrance 有两条出边：click:book → catalog, esc → entrance', () {
    final List<Transition> entranceOut = Transitions.transitionsFrom('entrance');
    expect(entranceOut.length, 2);

    final Transition clickBook = entranceOut.firstWhere(
      (e) => e.event == 'click:book',
      orElse: () => throw StateError('entrance 的 click:book 转换缺失'),
    );
    expect(clickBook.to, 'catalog');

    final Transition esc = entranceOut.firstWhere(
      (e) => e.event == 'esc',
      orElse: () => throw StateError('entrance 的 esc 转换缺失'),
    );
    expect(esc.to, 'entrance');
  });

  test('所有状态转换的完整性：每个 (from, event) 对最多只有一条边', () {
    final Map<String, String> seen = <String, String>{};

    for (final Transition e in Transitions.edges) {
      final String key = '${e.from}:${e.event}';
      expect(seen.containsKey(key), isFalse,
          reason: '重复的转换：$key → ${e.to}（已有到 ${seen[key]} 的映射）');
      seen[key] = e.to;
    }
  });

  test('所有 (from, event) 对的 to 都是有效状态', () {
    for (final Transition e in Transitions.edges) {
      expect(Transitions.stateIds.contains(e.to), isTrue,
          reason: '${e.from}:${e.event} → ${e.to}，但 ${e.to} 不在 stateIds 中');
    }
  });

  test('所有 from 都是有效状态', () {
    for (final Transition e in Transitions.edges) {
      expect(Transitions.stateIds.contains(e.from), isTrue,
          reason: '${e.from}:${e.event} → ${e.to}，但 ${e.from} 不在 stateIds 中');
    }
  });

  test('所有 event 都是非空字符串', () {
    for (final Transition e in Transitions.edges) {
      expect(e.event.isNotEmpty, isTrue, reason: '空 event 在 ${e.from} → ${e.to}');
    }
  });

  test('所有 from/to 都是非空字符串', () {
    for (final Transition e in Transitions.edges) {
      expect(e.from.isNotEmpty, isTrue);
      expect(e.to.isNotEmpty, isTrue);
    }
  });

  test('状态机图是连通的（忽略方向）', () {
    // 构建无向图的邻接表
    final Map<String, Set<String>> adj = <String, Set<String>>{};

    for (final Transition e in Transitions.edges) {
      adj.putIfAbsent(e.from, () => <String>{}).add(e.to);
      adj.putIfAbsent(e.to, () => <String>{}).add(e.from);
    }

    // BFS 从 entrance 开始
    final Set<String> visited = <String>{'entrance'};
    final List<String> queue = <String>['entrance'];

    while (queue.isNotEmpty) {
      final String current = queue.removeAt(0);
      for (final String neighbor in adj[current]!) {
        if (!visited.contains(neighbor)) {
          visited.add(neighbor);
          queue.add(neighbor);
        }
      }
    }

    expect(visited, Transitions.stateIds,
        reason: '状态机图不是连通的，以下状态不可达：${Transitions.stateIds.difference(visited)}');
  });

  test('状态机图中只有 entrance 有自环，其他状态无自环', () {
    for (final Transition e in Transitions.edges) {
      if (e.from == e.to) {
        // 只有 entrance 的自环是预期的
        expect(e.from, 'entrance', reason: '只有 entrance 可以有自环');
      } else {
        // 其他状态不应有自环（但可以有到自身的间接路径，如 catalog→bookletCover→catalog）
        expect(e.from, isNot(e.to), reason: '${e.from} 不应有自环到 ${e.to}');
      }
    }

    // 验证 catalog→bookletCover→catalog 这样的间接路径存在（这是预期的）
    expect(Transitions.canTransition('catalog', 'click:item'), isTrue); // catalog → bookletCover
    expect(Transitions.canTransition('bookletCover', 'esc'), isTrue); // bookletCover → catalog
  });

  test('状态机图没有悬空边（所有 from/to 都在 stateIds 中）', () {
    for (final Transition e in Transitions.edges) {
      expect(Transitions.stateIds.contains(e.from), isTrue);
      expect(Transitions.stateIds.contains(e.to), isTrue);
    }
  });

  test('状态机图没有重复边', () {
    final Set<String> edges = <String>{
      for (final Transition e in Transitions.edges) '${e.from}:${e.event}:${e.to}',
    };

    expect(edges.length, Transitions.edgeCount,
        reason: '存在重复边');
  });

  test('状态机图没有悬空节点（所有 stateIds 都在至少一条边中出现）', () {
    final Set<String> referenced = <String>{
      for (final Transition e in Transitions.edges) ...{e.from, e.to},
    };

    expect(Transitions.stateIds.difference(referenced), isEmpty,
        reason: '以下状态未在任何边中出现：${Transitions.stateIds.difference(referenced)}');
  });
}
