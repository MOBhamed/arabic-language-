import 'package:flutter/material.dart';

import 'editor_page.dart';
import 'store.dart';

/// «محرر اللغة» — تطبيق مستقل لكتابة برامج اللغة العربية وتشغيلها
/// بالمفسّر المضمّن (حزمة lugha). التطبيق عربي بالكامل واتجاهه RTL.
void main() {
  runApp(const LughaEditorApp());
}

class LughaEditorApp extends StatefulWidget {
  const LughaEditorApp({super.key});

  @override
  State<LughaEditorApp> createState() => _LughaEditorAppState();
}

class _LughaEditorAppState extends State<LughaEditorApp> {
  final AppStore _store = AppStore();
  double _fontSize = 16;
  bool _darkMode = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final fontSize = await _store.loadFontSize();
    final dark = await _store.loadDarkTheme();
    if (!mounted) return;
    setState(() {
      _fontSize = fontSize;
      _darkMode = dark;
    });
  }

  void _setFontSize(double value) {
    setState(() => _fontSize = value);
    _store.saveFontSize(value);
  }

  void _setDarkMode(bool value) {
    setState(() => _darkMode = value);
    _store.saveDarkTheme(value);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'محرر اللغة',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: EditorPage(
          fontSize: _fontSize,
          darkMode: _darkMode,
          onFontSizeChanged: _setFontSize,
          onDarkModeChanged: _setDarkMode,
        ),
      ),
    );
  }
}
