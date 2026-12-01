// اختبار دخان: يُقلع التطبيق، وتظهر شاشة المحرر وزر التشغيل،
// وتشغيل البرنامج الترحيبي يعرض نتيجته في وحدة الإخراج.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lugha_editor/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('يُقلع المحرر ويشغّل البرنامج الترحيبي', (tester) async {
    await tester.pumpWidget(const LughaEditorApp());
    await tester.pumpAndSettle();

    // عنوان التطبيق وزر التشغيل ظاهران.
    expect(find.text('محرر اللغة'), findsOneWidget);
    expect(find.text('تشغيل'), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);

    // تشغيل البرنامج المحمّل افتراضياً.
    await tester.tap(find.text('تشغيل'));
    await tester.pumpAndSettle();

    // من مخرجات البرنامج الترحيبي.
    expect(find.textContaining('أهلا يا'), findsWidgets);
    expect(find.textContaining('انتهى التنفيذ بنجاح'), findsOneWidget);
  });

  testWidgets('يستهلك مدخلات «اقرأ» بالترتيب ويعرض الأخطاء بالعربية',
      (tester) async {
    await tester.pumpWidget(const LughaEditorApp());
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    // الحقل الأول هو محرر الكود، والثاني هو لوحة مدخلات «اقرأ».
    final codeField = tester.widget<TextField>(fields.first);
    codeField.controller!.text =
        'متغير الاسم = اقرأ()؛\nاطبع("أهلا", الاسم)؛\n';
    await tester.enterText(fields.at(1), 'سارة');
    await tester.pumpAndSettle();

    await tester.tap(find.text('تشغيل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('أهلا سارة'), findsWidgets);

    // خطأ قسمة على صفر: رسالة عربية مع رقم السطر من نواة اللغة.
    codeField.controller!.text = 'اطبع(١ / ٠)؛\n';
    await tester.pumpAndSettle();
    await tester.tap(find.text('تشغيل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لا يمكن القسمة على صفر'), findsWidgets);
    expect(find.textContaining('خطأ في السطر 1'), findsWidgets);
  });
}
