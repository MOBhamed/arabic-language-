import 'token.dart';

/// خطأ في مرحلة التحليل (اللفظي أو النحوي) أو في زمن التشغيل.
/// كل رسائل الأخطاء في اللغة بالعربية، وتحمل رقم السطر والعمود إن توفّرا.
class LughaError implements Exception {
  final String message;
  final int? line;
  final int? column;

  LughaError(this.message, {this.line, this.column});

  factory LughaError.at(Token token, String message) =>
      LughaError(message, line: token.line, column: token.column);

  @override
  String toString() {
    if (line != null) {
      return 'خطأ في السطر $line${column != null ? '، العمود $column' : ''}: $message';
    }
    return 'خطأ: $message';
  }
}

/// إشارة داخلية لتنفيذ عبارة «أرجع» — ليست خطأً.
class ReturnSignal implements Exception {
  final Object? value;
  final bool hasValue;
  ReturnSignal(this.value, {this.hasValue = true});
}
