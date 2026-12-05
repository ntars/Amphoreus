import 'package:amphoreus/fsm/transitions.dart';
import 'package:flutter_test/flutter_test.dart';

/// FSM 转换完整性测试（手册 T-M4-01，权威边集 = attic/js-2026-11/js/fsm.js §6.2，共 22 条）。
void main() {
  test('状态数 = 10，边数 = 22', () {
    expect(Transitions.stateCount, 10);
    expect(Transitions.edgeCount, 22);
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

  test('所有子视图的 esc 返回各自权威目标', () {
    const Map<String, String> subViewEscTargets = <String, String>{
      'talk': 'bookletPage',
      'wikiDialog': 'bookletPage',
      'wikiError': 'bookletPage',
      'mail': 'catalog',
      'reward': 'catalog',
    };

    for (final MapEntry<String, String> entry in subViewEscTargets.entries) {
      final Transition escEdge = Transitions.edges.firstWhere(
        (e) => e.from == entry.key && e.event == 'esc',
        orElse: () => throw StateError('${entry.key} 没有 esc 转换'),
      );
      expect(escEdge.to, entry.value,
          reason: '${entry.key} 的 esc 应返回 ${entry.value}');
    }
  });

  test('entrance 没有 esc 自环（权威边集只有 click:book）', () {
    expect(
      Transitions.edges.any((e) => e.from == 'entrance' && e.event == 'esc'),
      isFalse,
      reason: '权威边集中 entrance 只有 click:book → catalog，不存在 esc 自环',
    );
  });

  test('catalog 到所有子视图的转换都存在', () {
    const Map<String, String> subViewEvents = <String, String>{
      'wikiDialog': 'click:term',
      'talk': 'click:mimi',
      'mail': 'click:mail',
      'reward': 'click:reward',
    };

    for (final MapEntry<String, String> entry in subViewEvents.entries) {
      final Transition transition = Transitions.edges.firstWhere(
        (e) => e.from == 'catalog' && e.to == entry.key,
        orElse: () => throw StateError('catalog 到 ${entry.key} 的转换缺失'),
      );
      expect(transition.event, entry.value,
          reason: 'catalog 到 ${entry.key} 应使用事件 ${entry.value}');
    }
  });

  test('catalog 有 7 条出边（click:item, esc, click:star, click:term, click:mail, click:reward, click:mimi）', () {
    final List<Transition> catalogOut = Transitions.transitionsFrom('catalog');
    expect(catalogOut.length, 7);

    const Set<String> expectedEvents = <String>{
      'click:item',
      'esc',
      'click:star',
      'click:term',
      'click:mail',
      'click:reward',
      'click:mimi',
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
    expect(coverToPage.event, 'click:cover');

    final Transition pageToCover = Transitions.edges.firstWhere(
      (e) => e.from == 'bookletPage' && e.to == 'bookletCover',
      orElse: () => throw StateError('bookletPage 到 bookletCover 的转换缺失'),
    );
    expect(pageToCover.event, 'esc');
  });

  test('star 状态返回 catalog', () {
    final Transition starToCatalog = Transitions.edges.firstWhere(
      (e) => e.from == 'star' && e.to == 'catalog',
      orElse: () => throw StateError('star 到 catalog 的转换缺失'),
    );
    expect(starToCatalog.event, 'esc');
  });

  test('catalog 的 esc 转换到 entrance（不是 catalog）', () {
    final Transition catalogEsc = Transitions.edges.firstWhere(
      (e) => e.from == 'catalog' && e.event == 'esc',
      orElse: () => throw StateError('catalog 的 esc 转换缺失'),
    );
    expect(catalogEsc.to, 'entrance', reason: 'catalog 的 esc 应返回 entrance');
  });

  test('各状态的 esc 按权威边集返回目标', () {
    const Map<String, String> escTargets = <String, String>{
      'catalog': 'entrance',
      'bookletCover': 'catalog',
      'bookletPage': 'bookletCover',
      'wikiDialog': 'bookletPage',
      'wikiError': 'bookletPage',
      'talk': 'bookletPage',
      'mail': 'catalog',
      'star': 'catalog',
      'reward': 'catalog',
    };

    for (final MapEntry<String, String> entry in escTargets.entries) {
      final Transition escTransition = Transitions.edges.firstWhere(
        (e) => e.from == entry.key && e.event == 'esc',
        orElse: () => throw StateError('${entry.key} 的 esc 转换缺失'),
      );
      expect(escTransition.to, entry.value,
          reason: '${entry.key} 的 esc 应返回 ${entry.value}');
    }
  });

  test('validate() 无问题', () {
    final String? error = Transitions.validate();
    expect(error, isNull, reason: '状态机验证失败：$error');
  });

  test('所有状态都有入边（无真正的起始态）', () {
    // entrance 的入边来自 catalog 的 esc，其他状态也都有入边
    expect(Transitions.startStates, isEmpty,
        reason: '所有状态都有入边，所以没有起始态');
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
      'click:term',
      'click:mail',
      'click:reward',
      'click:mimi',
    ];

    for (final String event in expectedEvents) {
      expect(catalogEvents.contains(event), isTrue,
          reason: 'catalog 缺少事件 $event');
    }
  });

  test('transitionsTo(catalog) 包含所有指向 catalog 的来源', () {
    final List<Transition> catalogIn = Transitions.transitionsTo('catalog');

    // 权威边集中 catalog 的入边来源：entrance, bookletCover, star, mail, reward
    const List<String> expectedSources = <String>[
      'entrance',
      'bookletCover',
      'star',
      'mail',
      'reward',
    ];

    final Set<String> actualSources = <String>{
      for (final Transition e in catalogIn) e.from,
    };

    expect(actualSources, expectedSources.toSet(),
        reason: 'catalog 的入边来源不匹配：实际=$actualSources，期望=$expectedSources');
  });

  test('transitionsTo(entrance) 只包含 catalog（权威边集中无 entrance 自环）', () {
    final List<Transition> entranceIn = Transitions.transitionsTo('entrance');

    const Set<String> expectedSources = <String>{
      'catalog',
    };

    final Set<String> actualSources = <String>{
      for (final Transition e in entranceIn) e.from,
    };

    expect(actualSources, expectedSources);
  });

  test('canTransition() 对已知转换返回 true', () {
    expect(Transitions.canTransition('entrance', 'click:book'), isTrue);
    expect(Transitions.canTransition('catalog', 'esc'), isTrue);
    expect(Transitions.canTransition('bookletCover', 'click:cover'), isTrue);
    expect(Transitions.canTransition('star', 'esc'), isTrue);
  });

  test('canTransition() 对未知转换返回 false', () {
    expect(Transitions.canTransition('entrance', 'click:star'), isFalse);
    expect(Transitions.canTransition('catalog', 'click:book'), isFalse);
    expect(Transitions.canTransition('star', 'click:back'), isFalse);
  });

  test('next() 对已知转换返回目标状态', () {
    expect(Transitions.next('entrance', 'click:book'), 'catalog');
    expect(Transitions.next('catalog', 'esc'), 'entrance');
    expect(Transitions.next('bookletCover', 'click:cover'), 'bookletPage');
    expect(Transitions.next('star', 'esc'), 'catalog');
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

  test('wikiDialog 有三条出边：error → wikiError, talk → talk, esc → bookletPage', () {
    final List<Transition> wikiOut = Transitions.transitionsFrom('wikiDialog');
    expect(wikiOut.length, 3);

    final Set<String> actualTargets = <String>{
      for (final Transition e in wikiOut) e.to,
    };

    expect(actualTargets, <String>{'wikiError', 'talk', 'bookletPage'});
  });

  test('所有 leaf 状态（talk/wikiDialog/wikiError/mail/reward/star）的 esc 返回权威目标', () {
    const Map<String, String> leafEscTargets = <String, String>{
      'talk': 'bookletPage',
      'wikiDialog': 'bookletPage',
      'wikiError': 'bookletPage',
      'mail': 'catalog',
      'reward': 'catalog',
      'star': 'catalog',
    };

    for (final MapEntry<String, String> entry in leafEscTargets.entries) {
      final Transition escEdge = Transitions.edges.firstWhere(
        (e) => e.from == entry.key && e.event == 'esc',
        orElse: () => throw StateError('${entry.key} 没有 esc 转换'),
      );
      expect(escEdge.to, entry.value,
          reason: '${entry.key} 的 esc 应返回 ${entry.value}');
    }
  });

  test('bookletCover 的 esc 返回 catalog，bookletPage 的 esc 返回 bookletCover', () {
    final Transition coverEsc = Transitions.edges.firstWhere(
      (e) => e.from == 'bookletCover' && e.event == 'esc',
      orElse: () => throw StateError('bookletCover 的 esc 转换缺失'),
    );
    expect(coverEsc.to, 'catalog');

    final Transition pageEsc = Transitions.edges.firstWhere(
      (e) => e.from == 'bookletPage' && e.event == 'esc',
      orElse: () => throw StateError('bookletPage 的 esc 转换缺失'),
    );
    expect(pageEsc.to, 'bookletCover');
  });

  test('entrance 只有一条出边：click:book → catalog（无 esc 自环）', () {
    final List<Transition> entranceOut = Transitions.transitionsFrom('entrance');
    expect(entranceOut.length, 1);

    final Transition clickBook = entranceOut.firstWhere(
      (e) => e.event == 'click:book',
      orElse: () => throw StateError('entrance 的 click:book 转换缺失'),
    );
    expect(clickBook.to, 'catalog');

    expect(
      entranceOut.any((e) => e.event == 'esc'),
      isFalse,
      reason: '权威边集中 entrance 没有 esc 自环',
    );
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

  test('状态机图无自环（权威边集中没有 from == to 的边）', () {
    for (final Transition e in Transitions.edges) {
      expect(e.from, isNot(e.to),
          reason: '${e.from} 不应有自环到 ${e.to}');
    }

    // 验证权威边集中的典型路径仍然存在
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
