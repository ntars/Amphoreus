import 'package:amphoreus/fsm/transitions.dart';

void main() {
  // ignore: avoid_print
  print('=== FSM Validation ===');
  // ignore: avoid_print
  print('States: ${Transitions.stateIds.length}');
  // ignore: avoid_print
  print('Edges: ${Transitions.edgeCount}');

  // Print all transitions grouped by source state
  for (final state in Transitions.stateIds) {
    final transitions = Transitions.transitionsFrom(state);
    if (transitions.isNotEmpty) {
      // ignore: avoid_print
      print('\n  $state →');
      for (final t in transitions) {
        // ignore: avoid_print
        print('    ${t.event} → ${t.to}');
      }
    } else {
      // ignore: avoid_print
      print('\n  $state → (no outgoing transitions)');
    }
  }

  // Validate
  final error = Transitions.validate();
  if (error != null) {
    // ignore: avoid_print
    print('\nVALIDATION FAILED: $error');
  } else {
    // ignore: avoid_print
    print('\n✓ FSM validation passed (no orphaned or unreferenced states)');
  }

  // Check start and end states
  // ignore: avoid_print
  print('\nStart states: ${Transitions.startStates}');
  // ignore: avoid_print
  print('End states: ${Transitions.endStates}');

  // Check reachability of all states from entrance
  // ignore: avoid_print
  print('\nReachability from entrance:');
  final Set<String> reachable = <String>{'entrance'};
  bool changed;
  do {
    changed = false;
    for (final edge in Transitions.edges) {
      if (reachable.contains(edge.from) && !reachable.contains(edge.to)) {
        reachable.add(edge.to);
        changed = true;
      }
    }
  } while (changed);

  final unreachable = Transitions.stateIds.difference(reachable);
  if (unreachable.isNotEmpty) {
    // ignore: avoid_print
    print('  Unreachable states: $unreachable');
  } else {
    // ignore: avoid_print
    print('  All ${Transitions.stateIds.length} states reachable from entrance ✓');
  }
}
