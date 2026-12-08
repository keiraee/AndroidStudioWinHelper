import 'dart:io';

import 'package:androidstudiowinhelper/core/log_manager.dart';
import 'package:androidstudiowinhelper/pages/detect_page.dart';
import 'package:androidstudiowinhelper/ui/mimo_theme.dart';
import 'package:flutter/material.dart';

void main() {
  LogManager.instance.init();
  LogManager.instance.write(
    'App',
    '启动 AndroidStudioWinHelper，日志目录=${LogManager.instance.logDirPath}',
  );
  LogManager.instance.cleanupOldLogs(keepDays: 30);
  ThemeController.instance.init();
  Widget app = const AndroidStudioWinHelperApp();
  if (Platform.isWindows) {
    app = ExcludeSemantics(child: app);
  }
  runApp(app);
}

class AndroidStudioWinHelperApp extends StatelessWidget {
  const AndroidStudioWinHelperApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (context, mode, _) => MaterialApp(
        title: 'AndroidStudioWinHelper',
        debugShowCheckedModeBanner: false,
        theme: MimoTheme.light(),
        darkTheme: MimoTheme.dark(),
        themeMode: mode,
        home: const DetectPage(),
      ),
    );
  }
}
