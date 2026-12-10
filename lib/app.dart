import 'package:material_ui/material_ui.dart';

import 'stage/stage.dart';

const String appVersion = '1.0.0';

/// 全局应用根。
///
/// 版本号由 `pubspec.yaml` 单一源提供（R-AMP-02），此处不硬编码版本。
/// PWA 支持：`start_url`、`theme_color`、`display=standalone`。
class AmphoreusApp extends StatefulWidget {
  const AmphoreusApp({super.key});

  @override
  State<AmphoreusApp> createState() => _AmphoreusAppState();
}

class _AmphoreusAppState extends State<AmphoreusApp> {
  Object? error;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text(
                'Amphoreus 加载异常',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Text(
                error.toString(),
                style: const TextStyle(fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => setState(() => error = null),
                child: const Text('刷新页面'),
              ),
            ],
          ),
        ),
      );
    }

    return MaterialApp(
      title: 'Amphoreus',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B1A24)),
        useMaterial3: true,
      ),
      home: Stage(
        onError: (Object e) => setState(() => error = e),
      ),
    );
  }
}

