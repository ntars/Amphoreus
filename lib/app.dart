import 'package:material_ui/material_ui.dart';

import 'stage/stage.dart';

const String appVersion = '0.0.1';

/// 全局应用根。
///
/// 版本号由 `pubspec.yaml` 单一源提供（R-AMP-02），此处不硬编码版本。
class AmphoreusApp extends StatelessWidget {
  const AmphoreusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Amphoreus',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B1A24)),
        useMaterial3: true,
      ),
      home: const Stage(),
    );
  }
}
