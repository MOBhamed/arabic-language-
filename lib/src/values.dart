import 'ast.dart';
import 'environment.dart';
import 'interpreter.dart';
import 'token.dart';

/// أي قيمة قابلة للاستدعاء في اللغة (دالة، صنف، دالة مكتبية).
abstract class LughaCallable {
  String get callableName;
  int get arity; // -1 تعني عدداً متغيراً من الوسائط
  Object? call(Interpreter interpreter, List<Object?> args, Token token);
}

/// دالة معرّفة من المستخدم (أو طريقة في صنف).
class LughaFunction implements LughaCallable {
  final FunctionData data;
  final Environment closure;
  final LughaClass? definingClass; // الصنف الذي عُرّفت فيه (للطُّرق فقط)
  final bool isConstructor;
  final LughaInstance? boundThis;

  LughaFunction(this.data, this.closure,
      {this.definingClass, this.isConstructor = false, this.boundThis});

  LughaFunction bindThis(LughaInstance instance) => LughaFunction(
        data,
        closure,
        definingClass: definingClass,
        isConstructor: isConstructor,
        boundThis: instance,
      );

  @override
  String get callableName => data.name.lexeme;

  @override
  int get arity => data.params.length;

  @override
  Object? call(Interpreter interpreter, List<Object?> args, Token token) =>
      interpreter.invokeFunction(this, args, token);

  @override
  String toString() => '<دالة $callableName>';
}

/// دالة من المكتبة القياسية مكتوبة بـ Dart.
class NativeFunction implements LughaCallable {
  @override
  final String callableName;
  @override
  final int arity;
  final Object? Function(Interpreter, List<Object?>, Token) _impl;

  NativeFunction(this.callableName, this.arity, this._impl);

  @override
  Object? call(Interpreter interpreter, List<Object?> args, Token token) =>
      _impl(interpreter, args, token);

  @override
  String toString() => '<دالة مكتبية $callableName>';
}

/// صنف في اللغة.
class LughaClass implements LughaCallable {
  final String name;
  final LughaClass? superclass;
  final bool isAbstract;
  final Environment declarationEnv;

  /// طُرق الكائنات (غير الثابتة) المعرّفة في هذا الصنف مباشرة.
  final Map<String, LughaFunction> methods = {};

  /// طُرق ثابتة (static) معرّفة في هذا الصنف مباشرة.
  final Map<String, LughaFunction> staticMethods = {};

  /// أسماء الطُّرق المجردة المصرّح بها في هذا الصنف (بلا تنفيذ).
  final Set<String> abstractMethods = {};

  /// تصريحات حقول الكائنات وحقول ثابتة.
  final List<FieldDecl> instanceFields = [];
  final List<FieldDecl> staticFields = [];

  /// قيم الحقول الثابتة.
  final Map<String, Object?> statics = {};

  /// خريطة الخصوصية: اسم العضو ← هل هو خاص؟ (تشمل الحقول والطُّرق).
  final Map<String, bool> memberIsPrivate = {};

  LughaFunction? constructorFn;

  LughaClass(this.name,
      {this.superclass,
      this.isAbstract = false,
      required this.declarationEnv});

  /// يبحث عن طريقة كائن في هذا الصنف ثم في الأجداد.
  LughaFunction? findMethod(String methodName) {
    if (methods.containsKey(methodName)) return methods[methodName];
    return superclass?.findMethod(methodName);
  }

  LughaFunction? findStaticMethod(String methodName) {
    if (staticMethods.containsKey(methodName)) {
      return staticMethods[methodName];
    }
    return superclass?.findStaticMethod(methodName);
  }

  bool hasStatic(String memberName) =>
      statics.containsKey(memberName) ||
      staticMethods.containsKey(memberName) ||
      (superclass?.hasStatic(memberName) ?? false);

  Object? getStatic(String memberName) {
    if (statics.containsKey(memberName)) return statics[memberName];
    if (staticMethods.containsKey(memberName)) {
      return staticMethods[memberName];
    }
    return superclass?.getStatic(memberName);
  }

  void setStatic(String memberName, Object? value) {
    LughaClass? c = this;
    while (c != null) {
      if (c.staticFields.any((f) => f.name.lexeme == memberName) ||
          c.statics.containsKey(memberName)) {
        c.statics[memberName] = value;
        return;
      }
      c = c.superclass;
    }
    statics[memberName] = value;
  }

  /// الصنف الذي صرّح بالعضو المسمّى (لبحث الخصوصية).
  LughaClass? memberOwner(String memberName) {
    if (memberIsPrivate.containsKey(memberName)) return this;
    return superclass?.memberOwner(memberName);
  }

  bool declaresMember(String memberName) =>
      memberIsPrivate.containsKey(memberName);

  /// البنّاء الفعّال: بنّاء هذا الصنف أو الموروث من أقرب جدّ.
  LughaFunction? effectiveConstructor() =>
      constructorFn ?? superclass?.effectiveConstructor();

  /// الطُّرق المجردة التي لم تُنفَّذ بعد في سلسلة هذا الصنف.
  Set<String> unimplementedAbstracts() {
    final result = <String>{};
    final implemented = <String>{};
    LughaClass? c = this;
    while (c != null) {
      implemented.addAll(c.methods.keys);
      for (final a in c.abstractMethods) {
        if (!implemented.contains(a)) result.add(a);
      }
      c = c.superclass;
    }
    return result;
  }

  @override
  String get callableName => name;

  @override
  int get arity => effectiveConstructor()?.arity ?? 0;

  @override
  Object? call(Interpreter interpreter, List<Object?> args, Token token) =>
      interpreter.instantiate(this, args, token);

  @override
  String toString() => 'صنف $name';
}

/// كائن (مثيل) من صنف.
class LughaInstance {
  final LughaClass klass;
  final Map<String, Object?> fields = {};

  LughaInstance(this.klass);

  @override
  String toString() => 'كائن من صنف ${klass.name}';
}

/// قيمة «الأب»: تربط الصنف الأب بالكائن الحالي للوصول إلى طُرق الأب وبنّائه.
class SuperBinding {
  final LughaClass superclass;
  final LughaInstance instance;
  SuperBinding(this.superclass, this.instance);
}
