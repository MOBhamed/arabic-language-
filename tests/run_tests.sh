#!/usr/bin/env bash
# مشغّل اختبارات اللغة: ينفّذ كل ملف .lugha في هذا المجلد ويقارن الناتج.
# - اختبار عادي: ملف <name>.expected يحوي الخرج المتوقع حرفياً.
# - اختبار خطأ: ملف <name>.expected_error يحوي نصاً يجب أن يظهر في رسالة
#   الخطأ، ويجب أن يخرج البرنامج برمز غير صفري.
# - ملف <name>.input (اختياري) يُمرَّر إلى دخل البرنامج (لاختبار «اقرأ»).
set -u
cd "$(dirname "$0")/.."

DART="${DART:-$HOME/workspace/tools/flutter/bin/dart}"
if [ ! -x "$DART" ]; then DART="$(command -v dart)"; fi
if [ -z "${DART:-}" ]; then echo "لم يتم العثور على Dart SDK" >&2; exit 2; fi

pass=0
fail=0
failed_names=""

for f in tests/*.lugha; do
  name="$(basename "$f" .lugha)"
  input="tests/$name.input"
  [ -f "$input" ] || input=/dev/null

  if [ -f "tests/$name.expected_error" ]; then
    out="$(timeout 20 "$DART" bin/run.dart "$f" < "$input" 2>&1 >/dev/null)"
    code=$?
    needle="$(cat "tests/$name.expected_error")"
    if [ $code -ne 0 ] && [[ "$out" == *"$needle"* ]]; then
      echo "ناجح  $name (خطأ متوقع)"
      pass=$((pass + 1))
    else
      echo "فاشل  $name — توقّعنا خطأً يحوي: $needle"
      echo "       الخرج الفعلي (رمز الخروج $code): $out"
      fail=$((fail + 1)); failed_names="$failed_names $name"
    fi
  else
    out="$(timeout 20 "$DART" bin/run.dart "$f" < "$input" 2>/dev/null)"
    code=$?
    expected="$(cat "tests/$name.expected")"
    if [ $code -eq 0 ] && [ "$out" == "$expected" ]; then
      echo "ناجح  $name"
      pass=$((pass + 1))
    else
      echo "فاشل  $name (رمز الخروج $code)"
      diff <(printf '%s\n' "$expected") <(printf '%s\n' "$out") | head -10
      fail=$((fail + 1)); failed_names="$failed_names $name"
    fi
  fi
done

echo "----------------------------------------"
echo "النتيجة: $pass ناجح / $fail فاشل من أصل $((pass + fail))"
[ $fail -eq 0 ]
