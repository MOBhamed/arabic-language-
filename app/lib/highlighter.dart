import 'package:flutter/material.dart';

/// ملوّن صياغي صغير ومكتفٍ ذاتياً لكود اللغة.
///
/// الواجهة العامة لحزمة اللغة (`package:lugha/lugha.dart`) لا تُصدّر
/// المحلّل اللفظي ولا رموزه — فهي تُصدّر المحرّك فقط — لذلك يعيد هذا
/// الملف تصنيف النص محلياً: كلمات مفتاحية، دوال مكتبة قياسية، نصوص،
/// أرقام، تعليقات. التصنيف يطابق قواعد اللغة في DESIGN.md (قسم ٣ و٤):
/// تسامح مع الهمزات، حذف التشكيل عند مطابقة الكلمات، أرقام مشرقية،
/// تعليقات // و# و/* */ المتداخلة.
class LughaHighlighter {
  /// الكلمات المفتاحية بعد التوحيد (همزات موحّدة وتشكيل محذوف).
  static const Set<String> _keywords = {
    'متغير', 'ثابت', 'صنف', 'يرث', 'اذا', 'مجرد', 'والا', 'الا', 'خاص',
    'طالما', 'عام', 'كرر', 'هذا', 'لكل', 'الاب', 'في', 'بناء', 'دالة',
    'صح', 'ارجع', 'خطأ', 'و', 'عدم', 'او', 'ليس',
  };

  /// دوال المكتبة القياسية بعد التوحيد.
  static const Set<String> _builtins = {
    'اطبع', 'اقرا', 'طول', 'نوع', 'عدد', 'نص', 'اضف', 'مفاتيح', 'يحتوي',
    'اقتطع', 'جذر', 'قوة', 'مطلق', 'ادنى', 'اقصى', 'عشوائي',
  };

  static bool _isDigit(int c) =>
      (c >= 0x30 && c <= 0x39) || // 0-9
      (c >= 0x660 && c <= 0x669) || // ٠-٩
      (c >= 0x6F0 && c <= 0x6F9); // ۰-۹

  static bool _isDiacritic(int c) =>
      (c >= 0x64B && c <= 0x652) || c == 0x670 || (c >= 0x6D6 && c <= 0x6ED);

  static bool _isWordChar(int c) {
    if (c == 0x5F) return true; // _
    if (_isDigit(c) || _isDiacritic(c)) return true;
    if (c >= 0x41 && c <= 0x5A) return true; // A-Z
    if (c >= 0x61 && c <= 0x7A) return true; // a-z
    if (c >= 0x621 && c <= 0x64A) return true; // حروف عربية أساسية
    if (c >= 0x66E && c <= 0x6D3) return true; // حروف عربية ممتدة
    if (c >= 0x6FA && c <= 0x6FC) return true;
    if (c == 0x6FF) return true;
    return false;
  }

  /// يوحد الكلمة لمطابقة الكلمات المفتاحية: يحذف التشكيل ويوحد الهمزات.
  static String _normalize(String word) {
    final buf = StringBuffer();
    for (final c in word.runes) {
      if (_isDiacritic(c)) continue;
      if (c == 0x623 || c == 0x625 || c == 0x622 || c == 0x671) {
        buf.writeCharCode(0x627); // أ إ آ ٱ ← ا
      } else {
        buf.writeCharCode(c);
      }
    }
    return buf.toString();
  }

  static _Palette _palette(bool dark) => dark
      ? const _Palette(
          keyword: Color(0xFFC586C0),
          builtin: Color(0xFF4EC9B0),
          string: Color(0xFFCE9178),
          number: Color(0xFFB5CEA8),
          comment: Color(0xFF6A9955),
        )
      : const _Palette(
          keyword: Color(0xFFAF00DB),
          builtin: Color(0xFF267F99),
          string: Color(0xFFA31515),
          number: Color(0xFF098658),
          comment: Color(0xFF008000),
        );

  /// يحوّل نص المصدر إلى مقاطع ملوّنة جاهزة للعرض داخل [TextSpan].
  static List<TextSpan> spansFor(String source, TextStyle base, bool dark) {
    final pal = _palette(dark);
    final spans = <TextSpan>[];
    final n = source.length;
    var i = 0;

    void emit(int from, int to, TextStyle style) {
      if (to > from) {
        spans.add(TextSpan(text: source.substring(from, to), style: style));
      }
    }

    while (i < n) {
      final start = i;
      final c = source.codeUnitAt(i);

      // تعليق سطر: // أو #
      if ((c == 0x2F && i + 1 < n && source.codeUnitAt(i + 1) == 0x2F) ||
          c == 0x23) {
        while (i < n && source.codeUnitAt(i) != 0x0A) {
          i++;
        }
        emit(start, i,
            base.copyWith(color: pal.comment, fontStyle: FontStyle.italic));
        continue;
      }

      // تعليق كتلة متداخل /* ... */
      if (c == 0x2F && i + 1 < n && source.codeUnitAt(i + 1) == 0x2A) {
        var depth = 0;
        while (i < n) {
          if (source.codeUnitAt(i) == 0x2F &&
              i + 1 < n &&
              source.codeUnitAt(i + 1) == 0x2A) {
            depth++;
            i += 2;
          } else if (source.codeUnitAt(i) == 0x2A &&
              i + 1 < n &&
              source.codeUnitAt(i + 1) == 0x2F) {
            depth--;
            i += 2;
            if (depth == 0) break;
          } else {
            i++;
          }
        }
        emit(start, i,
            base.copyWith(color: pal.comment, fontStyle: FontStyle.italic));
        continue;
      }

      // نص بين علامتي تنصيص (يدعم الهروب والامتداد على أسطر)
      if (c == 0x22) {
        i++;
        while (i < n) {
          final ch = source.codeUnitAt(i);
          if (ch == 0x5C) {
            i += 2; // حرف مهرب
          } else if (ch == 0x22) {
            i++;
            break;
          } else {
            i++;
          }
        }
        if (i > n) i = n;
        emit(start, i, base.copyWith(color: pal.string));
        continue;
      }

      // عدد (غربي أو مشرقي، بفاصلة عشرية . أو ٫)
      if (_isDigit(c)) {
        while (i < n && _isDigit(source.codeUnitAt(i))) {
          i++;
        }
        if (i < n &&
            (source.codeUnitAt(i) == 0x2E || source.codeUnitAt(i) == 0x66B) &&
            i + 1 < n &&
            _isDigit(source.codeUnitAt(i + 1))) {
          i++;
          while (i < n && _isDigit(source.codeUnitAt(i))) {
            i++;
          }
        }
        emit(start, i, base.copyWith(color: pal.number));
        continue;
      }

      // كلمة: معرّف أو كلمة مفتاحية أو دالة قياسية
      if (_isWordChar(c)) {
        while (i < n && _isWordChar(source.codeUnitAt(i))) {
          i++;
        }
        final word = _normalize(source.substring(start, i));
        if (_keywords.contains(word)) {
          emit(start, i,
              base.copyWith(color: pal.keyword, fontWeight: FontWeight.bold));
        } else if (_builtins.contains(word)) {
          emit(start, i, base.copyWith(color: pal.builtin));
        } else {
          emit(start, i, base);
        }
        continue;
      }

      // أي حرف آخر (عوامل وفواصل ومسافات)
      i++;
      emit(start, i, base);
    }
    return spans;
  }
}

class _Palette {
  final Color keyword;
  final Color builtin;
  final Color string;
  final Color number;
  final Color comment;
  const _Palette({
    required this.keyword,
    required this.builtin,
    required this.string,
    required this.number,
    required this.comment,
  });
}

/// وحدة تحكّم تحرير تعرض النص ملوّناً صياغياً أثناء الكتابة.
class HighlightingController extends TextEditingController {
  bool _darkMode;

  HighlightingController({super.text, bool darkMode = true})
      : _darkMode = darkMode;

  bool get darkMode => _darkMode;

  /// عند تغيّر المظهر نُشعر المستمعين لإعادة بناء النص الملوّن.
  set darkMode(bool value) {
    if (_darkMode != value) {
      _darkMode = value;
      notifyListeners();
    }
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final spans = LughaHighlighter.spansFor(text, base, darkMode);
    // إبراز منطقة التأليف (IME) بتسطيرها دون فقدان التلوين.
    final composing = value.composing;
    if (withComposing && composing.isValid && !composing.isCollapsed) {
      return TextSpan(
        style: base,
        children: _underlineRange(spans, composing, base),
      );
    }
    return TextSpan(style: base, children: spans);
  }

  List<TextSpan> _underlineRange(
      List<TextSpan> spans, TextRange range, TextStyle base) {
    final result = <TextSpan>[];
    var offset = 0;
    for (final span in spans) {
      final len = span.text!.length;
      final end = offset + len;
      if (end <= range.start || offset >= range.end) {
        result.add(span);
      } else {
        // جزء داخل منطقة التأليف: نضيف تسطيراً مع الحفاظ على لونه.
        final style = (span.style ?? base).copyWith(
          decoration: TextDecoration.underline,
        );
        result.add(TextSpan(text: span.text, style: style));
      }
      offset = end;
    }
    return result;
  }
}
