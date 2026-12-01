import 'ast.dart';
import 'environment.dart';
import 'errors.dart';
import 'stdlib.dart';
import 'token.dart';
import 'values.dart';

/// منفذ الإخراج: يستقبل سطراً واحداً في كل مرة (بدون حرف سطر جديد).
/// في واجهة الأوامر يُربط بـ stdout، وفي أي مضيف آخر (مثل تطبيق فلاتر)
/// يمكن ربطه بوحدة إخراج مرئية — المفسّر نفسه لا يعرف أين يذهب الإخراج.
typedef OutputSink = void Function(String line);

/// مزوّد الإدخال: يعيد سطراً واحداً عند استدعاء «اقرأ».
typedef InputProvider = String? Function();

/// مفسّر اللغة (شجرة AST تُنفَّذ مباشرة).
///
/// صُمّم ليكون قابلاً للتضمين كمكتبة: لا يعتمد على واجهة الأوامر ولا على
/// stdout مباشرة؛ الإخراج عبر [OutputSink] والإدخال عبر [InputProvider].
/// الدوال قيم من الدرجة الأولى (تُمرَّر وتُحفظ وتُستدعى لاحقاً كاستدعاءات
/// راجعة) — شرط مسبق لمكتبة واجهات مستقبلية (انظر DESIGN.md).
class Interpreter {
  final OutputSink _output;
  final InputProvider? _input;

  final Environment globals = Environment();
  late Environment _environment;

  /// مكدّس سياق الصنف المنفِّذ حالياً (لفرض خصوصية «خاص»).
  final List<LughaClass> _classContext = [];

  Interpreter({OutputSink? output, InputProvider? input})
      : _output = output ?? print,
        _input = input {
    _environment = globals;
    registerStdlib(globals);
  }

  /// يطبع سطراً عبر منفذ الإخراج.
  void emit(String line) => _output(line);

  /// يقرأ سطر إدخال واحداً (سلسلة فارغة عند غياب مزوّد إدخال).
  String readInputLine() => _input?.call() ?? '';

  void interpret(List<Stmt> statements) {
    try {
      for (final statement in statements) {
        _execute(statement);
      }
    } on ReturnSignal {
      throw LughaError('لا يمكن استخدام «أرجع» خارج أي دالة');
    }
  }

  // ---------- تنفيذ العبارات ----------

  void _execute(Stmt stmt) {
    switch (stmt) {
      case ExprStmt s:
        _eval(s.expression);
      case VarDeclStmt s:
        final value =
            s.initializer != null ? _eval(s.initializer!) : null;
        _environment.define(s.name.lexeme, value, isConst: s.isConst);
      case FunDeclStmt s:
        _environment.define(
            s.data.name.lexeme, LughaFunction(s.data, _environment));
      case ClassDeclStmt s:
        _declareClass(s);
      case IfStmt s:
        if (_isTruthy(_eval(s.condition))) {
          _execute(s.thenBranch);
        } else if (s.elseBranch != null) {
          _execute(s.elseBranch!);
        }
      case WhileStmt s:
        while (_isTruthy(_eval(s.condition))) {
          _execute(s.body);
        }
      case RepeatStmt s:
        final countValue = _eval(s.count);
        final n = _asNumber(countValue, s.keyword, 'عدد مرات «كرر»');
        for (var i = 0; i < n.toInt(); i++) {
          _execute(s.body);
        }
      case ForEachStmt s:
        _executeForEach(s);
      case BlockStmt s:
        executeBlock(s.statements, Environment(_environment));
      case ReturnStmt s:
        throw ReturnSignal(
          s.value != null ? _eval(s.value!) : null,
          hasValue: s.value != null,
        );
    }
  }

  void executeBlock(List<Stmt> statements, Environment environment) {
    final previous = _environment;
    try {
      _environment = environment;
      for (final statement in statements) {
        _execute(statement);
      }
    } finally {
      _environment = previous;
    }
  }

  void _executeForEach(ForEachStmt stmt) {
    final iterable = _eval(stmt.iterable);
    final List<Object?> items;
    if (iterable is List) {
      items = List<Object?>.from(iterable);
    } else if (iterable is String) {
      items = iterable.runes.map(String.fromCharCode).toList();
    } else if (iterable is Map) {
      items = iterable.keys.toList();
    } else {
      throw LughaError.at(stmt.variable,
          'لا يمكن استخدام «لكل» مع قيمة من نوع ${typeNameOf(iterable)}');
    }
    for (final item in items) {
      final env = Environment(_environment);
      env.define(stmt.variable.lexeme, item);
      final previous = _environment;
      try {
        _environment = env;
        _execute(stmt.body);
      } finally {
        _environment = previous;
      }
    }
  }

  void _declareClass(ClassDeclStmt stmt) {
    LughaClass? superclass;
    if (stmt.superclassName != null) {
      final sc = _environment.get(stmt.superclassName!);
      if (sc is! LughaClass) {
        throw LughaError.at(stmt.superclassName!,
            '«${stmt.superclassName!.lexeme}» ليس صنفاً فلا يمكن الوراثة منه');
      }
      superclass = sc;
    }

    _environment.define(stmt.name.lexeme, null);
    final klass = LughaClass(
      stmt.name.lexeme,
      superclass: superclass,
      isAbstract: stmt.isAbstract,
      declarationEnv: _environment,
    );

    for (final field in stmt.fields) {
      klass.memberIsPrivate[field.name.lexeme] = field.isPrivate;
      if (field.isStatic) {
        klass.staticFields.add(field);
      } else {
        klass.instanceFields.add(field);
      }
    }
    for (final method in stmt.methods) {
      klass.memberIsPrivate[method.name.lexeme] = method.isPrivate;
      if (method.isConstructor) {
        klass.constructorFn = LughaFunction(method.data!, _environment,
            definingClass: klass, isConstructor: true);
      } else if (method.isAbstract) {
        klass.abstractMethods.add(method.name.lexeme);
      } else {
        final fn =
            LughaFunction(method.data!, _environment, definingClass: klass);
        if (method.isStatic) {
          klass.staticMethods[method.name.lexeme] = fn;
        } else {
          klass.methods[method.name.lexeme] = fn;
        }
      }
    }

    // تهيئة الحقول الثابتة فور التصريح بالصنف.
    _classContext.add(klass);
    try {
      for (final field in klass.staticFields) {
        klass.statics[field.name.lexeme] =
            field.initializer != null ? _eval(field.initializer!) : null;
      }
    } finally {
      _classContext.removeLast();
    }

    _environment.assign(stmt.name, klass);
  }

  // ---------- استدعاء الدوال وإنشاء الكائنات ----------

  Object? invokeFunction(LughaFunction fn, List<Object?> args, Token token) {
    if (args.length != fn.arity) {
      throw LughaError.at(token,
          'الدالة «${fn.callableName}» تتوقّع ${fn.arity} وسيطاً لكنها استلمت ${args.length}');
    }
    final env = Environment(fn.closure);
    for (var i = 0; i < fn.data.params.length; i++) {
      env.define(fn.data.params[i].lexeme, args[i]);
    }
    final instance = fn.boundThis;
    if (instance != null) {
      env.define('هذا', instance);
      final dc = fn.definingClass;
      if (dc != null && dc.superclass != null) {
        env.define('الأب', SuperBinding(dc.superclass!, instance));
      }
    }
    if (fn.definingClass != null) _classContext.add(fn.definingClass!);
    try {
      executeBlock(fn.data.body, env);
    } on ReturnSignal catch (r) {
      if (fn.isConstructor) {
        if (r.hasValue) {
          throw LughaError.at(
              fn.data.name, 'لا يمكن إرجاع قيمة من البنّاء');
        }
        return instance;
      }
      return r.value;
    } finally {
      if (fn.definingClass != null) _classContext.removeLast();
    }
    if (fn.isConstructor) return instance;
    return null;
  }

  Object? instantiate(LughaClass klass, List<Object?> args, Token token) {
    if (klass.isAbstract) {
      throw LughaError.at(
          token, 'لا يمكن إنشاء كائن من الصنف المجرد «${klass.name}»');
    }
    final missing = klass.unimplementedAbstracts();
    if (missing.isNotEmpty) {
      throw LughaError.at(token,
          'الصنف «${klass.name}» لا ينفّذ الدوال المجردة التالية: ${missing.join('، ')}');
    }
    final instance = LughaInstance(klass);

    // تهيئة الحقول من الجدّ الأعلى نزولاً إلى الصنف نفسه.
    final chain = <LughaClass>[];
    for (LughaClass? c = klass; c != null; c = c.superclass) {
      chain.add(c);
    }
    for (final c in chain.reversed) {
      for (final field in c.instanceFields) {
        Object? value;
        if (field.initializer != null) {
          final env = Environment(c.declarationEnv)
            ..define('هذا', instance);
          if (c.superclass != null) {
            env.define('الأب', SuperBinding(c.superclass!, instance));
          }
          _classContext.add(c);
          final previous = _environment;
          try {
            _environment = env;
            value = _eval(field.initializer!);
          } finally {
            _environment = previous;
            _classContext.removeLast();
          }
        }
        instance.fields[field.name.lexeme] = value;
      }
    }

    final ctor = klass.effectiveConstructor();
    if (ctor != null) {
      ctor.bindThis(instance).call(this, args, token);
    } else if (args.isNotEmpty) {
      throw LughaError.at(
          token, 'الصنف «${klass.name}» لا يقبل وسائط عند الإنشاء');
    }
    return instance;
  }

  // ---------- تقييم التعابير ----------

  Object? _eval(Expr expr) {
    switch (expr) {
      case LiteralExpr e:
        return e.value;
      case GroupingExpr e:
        return _eval(e.inner);
      case VariableExpr e:
        return _environment.get(e.name);
      case ThisExpr e:
        try {
          return _environment.getByName('هذا', e.keyword);
        } on LughaError {
          throw LughaError.at(
              e.keyword, 'لا يمكن استخدام «هذا» إلا داخل طُرق الأصناف');
        }
      case SuperExpr e:
        try {
          return _environment.getByName('الأب', e.keyword);
        } on LughaError {
          throw LughaError.at(e.keyword,
              'لا يمكن استخدام «الأب» إلا داخل صنف يرث صنفاً آخر');
        }
      case AssignExpr e:
        final value = _eval(e.value);
        _environment.assign(e.name, value);
        return value;
      case LogicalExpr e:
        final left = _eval(e.left);
        if (e.operator.type == TokenType.kwOr) {
          if (_isTruthy(left)) return left;
        } else {
          if (!_isTruthy(left)) return left;
        }
        return _eval(e.right);
      case UnaryExpr e:
        final right = _eval(e.right);
        if (e.operator.type == TokenType.minus) {
          return -_asNumber(right, e.operator, 'العامل الأحادي «-»');
        }
        return !_isTruthy(right); // ليس
      case BinaryExpr e:
        return _evalBinary(e);
      case CallExpr e:
        final callee = _eval(e.callee);
        final args = [for (final a in e.arguments) _eval(a)];
        if (callee is! LughaCallable) {
          throw LughaError.at(e.paren,
              'لا يمكن استدعاء قيمة من نوع ${typeNameOf(callee)} — ليست دالة ولا صنفاً');
        }
        if (callee.arity >= 0 && args.length != callee.arity) {
          throw LughaError.at(e.paren,
              '«${callee.callableName}» تتوقّع ${callee.arity} وسيطاً لكنها استلمت ${args.length}');
        }
        return callee.call(this, args, e.paren);
      case GetExpr e:
        return _evalGet(e);
      case SetExpr e:
        final target = _eval(e.object);
        final value = _eval(e.value);
        _evalSet(target, e.name, value);
        return value;
      case IndexExpr e:
        final target = _eval(e.object);
        final index = _eval(e.index);
        return _evalIndex(target, index, e.bracket);
      case SetIndexExpr e:
        final target = _eval(e.object);
        final index = _eval(e.index);
        final value = _eval(e.value);
        _evalSetIndex(target, index, value, e.bracket);
        return value;
      case ListExpr e:
        return [for (final el in e.elements) _eval(el)];
      case MapExpr e:
        final map = <Object?, Object?>{};
        for (var i = 0; i < e.keys.length; i++) {
          map[_eval(e.keys[i])] = _eval(e.values[i]);
        }
        return map;
    }
  }

  Object? _evalBinary(BinaryExpr e) {
    final left = _eval(e.left);
    final right = _eval(e.right);
    final op = e.operator;
    switch (op.type) {
      case TokenType.equalEqual:
        return lughaEquals(left, right);
      case TokenType.bangEqual:
        return !lughaEquals(left, right);
      case TokenType.plus:
        if (left is double && right is double) return left + right;
        if (left is String || right is String) {
          return stringify(left) + stringify(right);
        }
        if (left is List && right is List) {
          return [...left, ...right];
        }
        throw LughaError.at(op,
            'عامل «+» يحتاج عددين أو نصاً أو قائمتين، ووجد ${typeNameOf(left)} و${typeNameOf(right)}');
      case TokenType.minus:
        return _num(left, op) - _num(right, op);
      case TokenType.star:
        return _num(left, op) * _num(right, op);
      case TokenType.slash:
        final r = _num(right, op);
        if (r == 0) throw LughaError.at(op, 'لا يمكن القسمة على صفر');
        return _num(left, op) / r;
      case TokenType.percent:
        final r = _num(right, op);
        if (r == 0) throw LughaError.at(op, 'لا يمكن حساب باقي القسمة على صفر');
        return _num(left, op) % r;
      case TokenType.greater:
        return _compare(left, right, op) > 0;
      case TokenType.greaterEqual:
        return _compare(left, right, op) >= 0;
      case TokenType.less:
        return _compare(left, right, op) < 0;
      case TokenType.lessEqual:
        return _compare(left, right, op) <= 0;
      default:
        throw LughaError.at(op, 'عامل غير معروف');
    }
  }

  int _compare(Object? left, Object? right, Token op) {
    if (left is double && right is double) return left.compareTo(right);
    if (left is String && right is String) return left.compareTo(right);
    throw LughaError.at(op,
        'لا يمكن المقارنة بين ${typeNameOf(left)} و${typeNameOf(right)}');
  }

  Object? _evalGet(GetExpr e) {
    final target = _eval(e.object);
    final name = e.name.lexeme;
    if (target is LughaInstance) {
      _assertAccess(target.klass, name, e.name);
      if (target.fields.containsKey(name)) return target.fields[name];
      final method = target.klass.findMethod(name);
      if (method != null) return method.bindThis(target);
      if (target.klass.hasStatic(name)) return target.klass.getStatic(name);
      throw LughaError.at(e.name,
          'الصنف «${target.klass.name}» لا يحتوي على عضو باسم «$name»');
    }
    if (target is SuperBinding) {
      if (name == 'بناء') {
        final ctor = target.superclass.effectiveConstructor();
        if (ctor == null) {
          throw LughaError.at(e.name,
              'الصنف الأب «${target.superclass.name}» ليس له بنّاء');
        }
        return ctor.bindThis(target.instance);
      }
      _assertAccess(target.superclass, name, e.name);
      if (target.instance.fields.containsKey(name)) {
        return target.instance.fields[name];
      }
      final method = target.superclass.findMethod(name);
      if (method != null) return method.bindThis(target.instance);
      throw LughaError.at(e.name,
          'الصنف الأب «${target.superclass.name}» لا يحتوي على عضو باسم «$name»');
    }
    if (target is LughaClass) {
      _assertAccess(target, name, e.name);
      if (target.hasStatic(name)) return target.getStatic(name);
      throw LughaError.at(
          e.name, 'الصنف «${target.name}» لا يحتوي على عضو ثابت باسم «$name»');
    }
    throw LughaError.at(e.name,
        'لا يمكن الوصول إلى عضو في قيمة من نوع ${typeNameOf(target)}');
  }

  void _evalSet(Object? target, Token name, Object? value) {
    final memberName = name.lexeme;
    if (target is LughaInstance) {
      _assertAccess(target.klass, memberName, name);
      target.fields[memberName] = value;
      return;
    }
    if (target is SuperBinding) {
      _assertAccess(target.superclass, memberName, name);
      target.instance.fields[memberName] = value;
      return;
    }
    if (target is LughaClass) {
      _assertAccess(target, memberName, name);
      target.setStatic(memberName, value);
      return;
    }
    throw LughaError.at(
        name, 'لا يمكن تعيين عضو في قيمة من نوع ${typeNameOf(target)}');
  }

  Object? _evalIndex(Object? target, Object? index, Token bracket) {
    if (target is List) {
      final i = _asIndex(index, bracket);
      if (i < 0 || i >= target.length) {
        throw LughaError.at(bracket,
            'فهرس خارج حدود القائمة: $i (طول القائمة ${target.length})');
      }
      return target[i];
    }
    if (target is String) {
      final i = _asIndex(index, bracket);
      final runes = target.runes.toList();
      if (i < 0 || i >= runes.length) {
        throw LughaError.at(bracket, 'فهرس خارج حدود النص: $i');
      }
      return String.fromCharCode(runes[i]);
    }
    if (target is Map) {
      return target[index];
    }
    throw LughaError.at(
        bracket, 'لا يمكن فهرسة قيمة من نوع ${typeNameOf(target)}');
  }

  void _evalSetIndex(
      Object? target, Object? index, Object? value, Token bracket) {
    if (target is List) {
      final i = _asIndex(index, bracket);
      if (i < 0 || i >= target.length) {
        throw LughaError.at(bracket,
            'فهرس خارج حدود القائمة: $i — استخدم «أضف» لإضافة عنصر جديد');
      }
      target[i] = value;
      return;
    }
    if (target is Map) {
      target[index] = value;
      return;
    }
    throw LughaError.at(
        bracket, 'لا يمكن التعيين بالفهرس في قيمة من نوع ${typeNameOf(target)}');
  }

  /// يفرض قاعدة «خاص»: العضو الخاص لا يُلمس إلا من طريقة يعرّفها صنفه نفسه.
  void _assertAccess(LughaClass start, String memberName, Token token) {
    LughaClass? c = start;
    while (c != null) {
      if (c.memberIsPrivate.containsKey(memberName)) {
        if (c.memberIsPrivate[memberName] == true) {
          final current =
              _classContext.isEmpty ? null : _classContext.last;
          if (current != c) {
            throw LughaError.at(token,
                'العضو «$memberName» خاص في الصنف «${c.name}» ولا يمكن الوصول إليه من خارج الصنف');
          }
        }
        return;
      }
      c = c.superclass;
    }
  }

  // ---------- أدوات قيم ----------

  bool _isTruthy(Object? value) {
    if (value == null) return false;
    if (value is bool) return value;
    return true;
  }

  double _num(Object? value, Token token) =>
      _asNumber(value, token, 'عملية حسابية');

  double _asNumber(Object? value, Token token, String context) {
    if (value is double) return value;
    throw LughaError.at(
        token, '$context تتوقّع عدداً لكنها وجدت ${typeNameOf(value)}');
  }

  int _asIndex(Object? index, Token bracket) {
    if (index is double && index == index.roundToDouble()) {
      return index.toInt();
    }
    throw LughaError.at(bracket, 'الفهرس يجب أن يكون عدداً صحيحاً');
  }

  /// تحويل أي قيمة إلى نص للطباعة والعرض.
  String stringify(Object? value) {
    if (value == null) return 'عدم';
    if (value is bool) return value ? 'صح' : 'خطأ';
    if (value is double) return formatNumber(value);
    if (value is String) return value;
    if (value is List) {
      return '[${value.map(stringify).join('، ')}]';
    }
    if (value is Map) {
      final parts = value.entries
          .map((en) => '${stringify(en.key)}: ${stringify(en.value)}');
      return '{${parts.join('، ')}}';
    }
    if (value is LughaInstance) {
      final describe = value.klass.findMethod('وصف');
      if (describe != null) {
        const token = Token(TokenType.identifier, 'وصف', null, 0, 0);
        final result = describe.bindThis(value).call(this, [], token);
        return stringify(result);
      }
      return 'كائن من صنف ${value.klass.name}';
    }
    if (value is LughaClass) return 'صنف ${value.name}';
    if (value is LughaCallable) return '<دالة ${value.callableName}>';
    return value.toString();
  }
}

/// تنسيق عدد للعرض: الأعداد الصحيحة بلا فاصلة عشرية.
String formatNumber(double d) {
  if (d.isFinite && d == d.roundToDouble() && d.abs() < 1e16) {
    return d.toInt().toString();
  }
  return d.toString();
}

/// اسم نوع القيمة بالعربية (تستخدمه دالة «نوع» ورسائل الأخطاء).
String typeNameOf(Object? value) {
  if (value == null) return 'عدم';
  if (value is bool) return 'قيمة منطقية';
  if (value is double) return 'عدد';
  if (value is String) return 'نص';
  if (value is List) return 'قائمة';
  if (value is Map) return 'قاموس';
  if (value is LughaInstance) return 'كائن من صنف ${value.klass.name}';
  if (value is LughaClass) return 'صنف';
  if (value is LughaCallable) return 'دالة';
  return 'قيمة';
}

/// مساواة اللغة: مقارنة عميقة للقوائم والقواميس، وهوية للكائنات.
bool lughaEquals(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!lughaEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key)) return false;
      if (!lughaEquals(a[key], b[key])) return false;
    }
    return true;
  }
  return a == b;
}
