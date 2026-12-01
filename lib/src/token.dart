enum TokenType {
  // رموز
  leftParen, rightParen, leftBrace, rightBrace,
  leftBracket, rightBracket, comma, colon, semicolon, dot,
  plus, minus, star, slash, percent,
  equal, equalEqual, bangEqual,
  less, lessEqual, greater, greaterEqual,

  // قيم حرفية ومعرّفات
  number, string, identifier,

  // كلمات مفتاحية
  kwVar, // متغير
  kwConst, // ثابت
  kwIf, // إذا
  kwElse, // وإلا / إلا
  kwWhile, // طالما
  kwRepeat, // كرر
  kwTimes, // مرات
  kwForEach, // لكل
  kwIn, // في
  kwFun, // دالة
  kwReturn, // أرجع
  kwClass, // صنف
  kwInherits, // يرث
  kwAbstract, // مجرد
  kwPrivate, // خاص
  kwPublic, // عام
  kwThis, // هذا
  kwSuper, // الأب
  kwCtor, // بناء
  kwTrue, // صح
  kwFalse, // خطأ
  kwNil, // عدم
  kwAnd, // و
  kwOr, // أو
  kwNot, // ليس

  eof,
}

class Token {
  final TokenType type;
  final String lexeme;
  final Object? literal;
  final int line;
  final int column;

  const Token(this.type, this.lexeme, this.literal, this.line, this.column);

  @override
  String toString() => 'Token($type, "$lexeme", $line:$column)';
}
