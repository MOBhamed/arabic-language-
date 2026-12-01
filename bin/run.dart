import 'dart:io';

import 'package:lugha/lugha.dart';

/// مشغّل واجهة الأوامر: dart run bin/run.dart <ملف.lugha>
void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('الاستخدام: dart run bin/run.dart <ملف.lugha>');
    exitCode = 64;
    return;
  }
  final file = File(args[0]);
  if (!file.existsSync()) {
    stderr.writeln('الملف غير موجود: ${args[0]}');
    exitCode = 66;
    return;
  }
  try {
    LughaEngine().run(file.readAsStringSync());
  } on LughaError catch (e) {
    stderr.writeln(e);
    exitCode = 1;
  }
}
