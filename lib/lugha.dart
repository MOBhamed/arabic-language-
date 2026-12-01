/// مكتبة اللغة العربية (اسم العمل المؤقت: lugha).
///
/// واجهة نظيفة للتضمين: أنشئ [LughaEngine] مع منفذ إخراج ومزوّد إدخال
/// اختياريين، ثم شغّل أي نص مصدر. لا تعتمد المكتبة على واجهة أوامر
/// ولا على stdout مباشرة — هذا شرط لمرحلة لاحقة تُضمَّن فيها اللغة
/// داخل تطبيق فلاتر مع مكتبة واجهات (انظر DESIGN.md، «مراحل مستقبلية»).
library;

import 'dart:io';

import 'src/errors.dart';
import 'src/interpreter.dart';
import 'src/lexer.dart';
import 'src/parser.dart';

export 'src/errors.dart' show LughaError;
export 'src/interpreter.dart' show OutputSink, InputProvider;

/// محرّك اللغة: نقطة الدخول الوحيدة اللازمة لتشغيل برامج اللغة.
class LughaEngine {
  final OutputSink _output;
  final InputProvider? _input;

  /// بدون وسيطات: الإخراج إلى stdout والإدخال من stdin (مناسب لواجهة الأوامر).
  LughaEngine({OutputSink? output, InputProvider? input})
      : _output = output ?? stdout.writeln,
        _input = input ?? (() => stdin.readLineSync());

  /// يشغّل نصاً مصدراً كاملاً. يرمي [LughaError] عند أي خطأ
  /// (لفظي أو نحوي أو زمن تشغيل) برسالة عربية ورقم سطر.
  void run(String source) {
    final tokens = Lexer(source).scanTokens();
    final statements = Parser(tokens).parse();
    final interpreter = Interpreter(output: _output, input: _input);
    interpreter.interpret(statements);
  }
}
