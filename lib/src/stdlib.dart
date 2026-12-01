import 'dart:math' as math;

import 'environment.dart';
import 'errors.dart';
import 'interpreter.dart';
import 'token.dart';
import 'values.dart';

/// المكتبة القياسية الصغيرة للّغة — دوال عالمية متاحة في كل برنامج.
/// الإخراج والإدخال يمران عبر واجهة المفسّر (منفذ إخراج/مزوّد إدخال)،
/// فلا تعتمد المكتبة على وحدة تحكّم بعينها.
void registerStdlib(Environment globals) {
  void reg(String name, int arity,
      Object? Function(Interpreter, List<Object?>, Token) impl) {
    globals.define(name, NativeFunction(name, arity, impl));
  }

  double needNumber(Object? v, Token t, String fn) {
    if (v is double) return v;
    throw LughaError.at(
        t, 'الدالة «$fn» تتوقّع عدداً لكنها وجدت ${typeNameOf(v)}');
  }

  // اطبع(قيم...): يطبع القيم مفصولة بمسافات في سطر واحد.
  reg('اطبع', -1, (interp, args, t) {
    interp.emit(args.map(interp.stringify).join(' '));
    return null;
  });

  // اقرأ(): يقرأ سطراً من الإدخال ويعيده نصاً.
  reg('اقرأ', 0, (interp, args, t) => interp.readInputLine());

  // طول(قيمة): طول نص أو قائمة أو قاموس.
  reg('طول', 1, (interp, args, t) {
    final v = args[0];
    if (v is String) return v.runes.length.toDouble();
    if (v is List) return v.length.toDouble();
    if (v is Map) return v.length.toDouble();
    throw LughaError.at(
        t, 'الدالة «طول» لا تعمل مع قيمة من نوع ${typeNameOf(v)}');
  });

  // نوع(قيمة): اسم نوع القيمة بالعربية.
  reg('نوع', 1, (interp, args, t) => typeNameOf(args[0]));

  // عدد(قيمة): تحويل نص أو قيمة منطقية إلى عدد.
  reg('عدد', 1, (interp, args, t) {
    final v = args[0];
    if (v is double) return v;
    if (v is bool) return v ? 1.0 : 0.0;
    if (v is String) {
      final normalized = v
          .replaceAllMapped(RegExp(r'[٠-٩]'),
              (m) => '${m.group(0)!.codeUnitAt(0) - 0x660}')
          .replaceAll('٫', '.');
      final parsed = double.tryParse(normalized.trim());
      if (parsed != null) return parsed;
    }
    throw LughaError.at(
        t, 'لا يمكن تحويل قيمة من نوع ${typeNameOf(v)} إلى عدد');
  });

  // نص(قيمة): تحويل أي قيمة إلى نص.
  reg('نص', 1, (interp, args, t) => interp.stringify(args[0]));

  // أضف(قائمة، عنصر): يضيف العنصر إلى نهاية القائمة ويعيدها.
  reg('أضف', 2, (interp, args, t) {
    final list = args[0];
    if (list is! List) {
      throw LughaError.at(t,
          'الدالة «أضف» تتوقّع قائمة أولاً لكنها وجدت ${typeNameOf(list)}');
    }
    list.add(args[1]);
    return list;
  });

  // مفاتيح(قاموس): قائمة بمفاتيح القاموس.
  reg('مفاتيح', 1, (interp, args, t) {
    final map = args[0];
    if (map is! Map) {
      throw LughaError.at(t,
          'الدالة «مفاتيح» تتوقّع قاموساً لكنها وجدت ${typeNameOf(map)}');
    }
    return map.keys.toList();
  });

  // يحتوي(حاوية، عنصر): فحص الاحتواء في نص أو قائمة أو قاموس (بالمفتاح).
  reg('يحتوي', 2, (interp, args, t) {
    final container = args[0];
    final item = args[1];
    if (container is String && item is String) {
      return container.contains(item);
    }
    if (container is List) {
      return container.any((e) => lughaEquals(e, item));
    }
    if (container is Map) return container.containsKey(item);
    throw LughaError.at(
        t, 'الدالة «يحتوي» لا تعمل مع قيمة من نوع ${typeNameOf(container)}');
  });

  // اقتطع(نص، بداية، نهاية): جزء من النص بين فهرسين (النهاية غير مشمولة).
  reg('اقتطع', 3, (interp, args, t) {
    final s = args[0];
    if (s is! String) {
      throw LughaError.at(t,
          'الدالة «اقتطع» تتوقّع نصاً لكنها وجدت ${typeNameOf(s)}');
    }
    final from = needNumber(args[1], t, 'اقتطع').toInt();
    final to = needNumber(args[2], t, 'اقتطع').toInt();
    final runes = s.runes.toList();
    if (from < 0 || to > runes.length || from > to) {
      throw LughaError.at(t,
          'حدود «اقتطع» خارج النص (من $from إلى $to وطول النص ${runes.length})');
    }
    return String.fromCharCodes(runes.sublist(from, to));
  });

  // دوال رياضية أساسية.
  reg('جذر', 1, (interp, args, t) {
    final v = needNumber(args[0], t, 'جذر');
    if (v < 0) throw LughaError.at(t, 'لا يمكن حساب جذر عدد سالب');
    return math.sqrt(v);
  });
  reg('قوة', 2, (interp, args, t) => math
      .pow(needNumber(args[0], t, 'قوة'), needNumber(args[1], t, 'قوة'))
      .toDouble());
  reg('مطلق', 1,
      (interp, args, t) => needNumber(args[0], t, 'مطلق').abs());
  reg('أدنى', 2, (interp, args, t) => math.min(
      needNumber(args[0], t, 'أدنى'), needNumber(args[1], t, 'أدنى')));
  reg('أقصى', 2, (interp, args, t) => math.max(
      needNumber(args[0], t, 'أقصى'), needNumber(args[1], t, 'أقصى')));
  reg('عشوائي', 0, (interp, args, t) => math.Random().nextDouble());
}
