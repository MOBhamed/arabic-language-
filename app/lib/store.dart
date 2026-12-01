import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// برنامج محفوظ على الجهاز.
class SavedProgram {
  final String id;
  String name;
  String code;
  int updatedAt; // مللي ثانية منذ العصر

  SavedProgram({
    required this.id,
    required this.name,
    required this.code,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'updatedAt': updatedAt,
      };

  factory SavedProgram.fromJson(Map<String, dynamic> json) => SavedProgram(
        id: json['id'] as String,
        name: json['name'] as String,
        code: json['code'] as String,
        updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      );
}

/// حفظ البرامج والإعدادات محلياً عبر shared_preferences
/// (تخزين مفتاح/قيمة على الجهاز نفسه — بلا خادم وبلا شبكة).
class AppStore {
  static const String _programsKey = 'lugha_programs_v1';
  static const String _currentKey = 'lugha_current_program_id';
  static const String _fontSizeKey = 'lugha_editor_font_size';
  static const String _darkKey = 'lugha_dark_theme';

  Future<List<SavedProgram>> loadPrograms() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_programsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => SavedProgram.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // بيانات تالفة: نبدأ من الصفر بدل تعطيل التطبيق.
      return [];
    }
  }

  Future<void> savePrograms(List<SavedProgram> programs) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(programs.map((p) => p.toJson()).toList());
    await prefs.setString(_programsKey, raw);
  }

  Future<String?> loadCurrentId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_currentKey);
  }

  Future<void> saveCurrentId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_currentKey);
    } else {
      await prefs.setString(_currentKey, id);
    }
  }

  Future<double> loadFontSize() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_fontSizeKey) ?? 16.0;
  }

  Future<void> saveFontSize(double size) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontSizeKey, size);
  }

  Future<bool> loadDarkTheme() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_darkKey) ?? true;
  }

  Future<void> saveDarkTheme(bool dark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_darkKey, dark);
  }
}
