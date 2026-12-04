import 'package:flutter/widgets.dart';

import 'app.dart';

/// 应用入口。初始化 Flutter 绑定后挂载 [AmphoreusApp]。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AmphoreusApp());
}
