import 'package:flutter_test/flutter_test.dart';

import 'package:amphoreus/app.dart';

void main() {
  testWidgets('舞台挂载并能渲染一帧', (WidgetTester tester) async {
    await tester.pumpWidget(const AmphoreusApp());
    await tester.pump();
    expect(find.byType(AmphoreusApp), findsOneWidget);
  });
}
