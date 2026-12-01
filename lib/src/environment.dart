import 'errors.dart';
import 'token.dart';

class _Slot {
  Object? value;
  final bool isConst;
  _Slot(this.value, this.isConst);
}

/// بيئة (نطاق) متسلسلة: كل بيئة تشير إلى البيئة المحيطة بها.
class Environment {
  final Environment? enclosing;
  final Map<String, _Slot> _values = {};

  Environment([this.enclosing]);

  void define(String name, Object? value, {bool isConst = false}) {
    _values[name] = _Slot(value, isConst);
  }

  bool isDefinedHere(String name) => _values.containsKey(name);

  Object? get(Token name) {
    final slot = _values[name.lexeme];
    if (slot != null) return slot.value;
    if (enclosing != null) return enclosing!.get(name);
    throw LughaError.at(name, 'الاسم «${name.lexeme}» غير معرّف');
  }

  Object? getByName(String name, Token token) {
    final slot = _values[name];
    if (slot != null) return slot.value;
    if (enclosing != null) return enclosing!.getByName(name, token);
    throw LughaError.at(token, 'الاسم «$name» غير معرّف');
  }

  void assign(Token name, Object? value) {
    final slot = _values[name.lexeme];
    if (slot != null) {
      if (slot.isConst) {
        throw LughaError.at(
            name, 'لا يمكن تغيير قيمة الثابت «${name.lexeme}»');
      }
      slot.value = value;
      return;
    }
    if (enclosing != null) {
      enclosing!.assign(name, value);
      return;
    }
    throw LughaError.at(name, 'الاسم «${name.lexeme}» غير معرّف');
  }
}
