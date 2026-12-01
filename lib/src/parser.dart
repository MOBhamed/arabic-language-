import 'ast.dart';
import 'errors.dart';
import 'token.dart';

/// المحلّل النحوي: نزول تكراري (Recursive Descent) يبني شجرة AST من الرموز.
/// كل رسائل الأخطاء بالعربية مع رقم السطر.
class Parser {
  final List<Token> _tokens;
  int _current = 0;

  Parser(this._tokens);

  List<Stmt> parse() {
    final statements = <Stmt>[];
    while (!_isAtEnd) {
      statements.add(_declaration());
    }
    return statements;
  }

  // ---------- أدوات مساعدة ----------

  Token get _peek => _tokens[_current];
  Token get _previous => _tokens[_current - 1];
  bool get _isAtEnd => _peek.type == TokenType.eof;

  bool _check(TokenType type) => !_isAtEnd && _peek.type == type;

  Token _advance() {
    if (!_isAtEnd) _current++;
    return _previous;
  }

  bool _match(List<TokenType> types) {
    for (final t in types) {
      if (_check(t)) {
        _advance();
        return true;
      }
    }
    return false;
  }

  Token _consume(TokenType type, String message) {
    if (_check(type)) return _advance();
    throw LughaError.at(_peek, message);
  }

  // ---------- التصريحات ----------

  Stmt _declaration() {
    if (_check(TokenType.kwClass) ||
        (_check(TokenType.kwAbstract) &&
            _tokens[_current + 1].type == TokenType.kwClass)) {
      return _classDeclaration();
    }
    if (_match([TokenType.kwFun])) return _functionDeclaration();
    if (_match([TokenType.kwVar])) return _varDeclaration(isConst: false);
    if (_match([TokenType.kwConst])) return _varDeclaration(isConst: true);
    return _statement();
  }

  Stmt _classDeclaration() {
    var isAbstract = false;
    if (_match([TokenType.kwAbstract])) isAbstract = true; // مجرد صنف
    _consume(TokenType.kwClass, 'توقّعت كلمة «صنف»');
    if (_match([TokenType.kwAbstract])) isAbstract = true; // صنف مجرد
    final name =
        _consume(TokenType.identifier, 'توقّعت اسم الصنف بعد «صنف»');
    Token? superclassName;
    if (_match([TokenType.kwInherits])) {
      superclassName =
          _consume(TokenType.identifier, 'توقّعت اسم الصنف الأب بعد «يرث»');
    }
    _consume(TokenType.leftBrace, 'توقّعت «{» قبل جسم الصنف');

    final fields = <FieldDecl>[];
    final methods = <MethodDecl>[];
    while (!_check(TokenType.rightBrace) && !_isAtEnd) {
      _classMember(fields, methods);
    }
    _consume(TokenType.rightBrace, 'توقّعت «}» بعد جسم الصنف');
    return ClassDeclStmt(name, superclassName,
        isAbstract: isAbstract, fields: fields, methods: methods);
  }

  void _classMember(List<FieldDecl> fields, List<MethodDecl> methods) {
    var isPrivate = false;
    var isStatic = false;
    var isAbstractMethod = false;
    // أعلام بأي ترتيب: خاص/عام، مجرد، ثابت (داخل الصنف «ثابت» تعني عضواً ثابتاً static)
    var scanning = true;
    while (scanning) {
      scanning = false;
      if (_match([TokenType.kwPrivate])) {
        isPrivate = true;
        scanning = true;
      } else if (_match([TokenType.kwPublic])) {
        scanning = true;
      } else if (_match([TokenType.kwAbstract])) {
        isAbstractMethod = true;
        scanning = true;
      } else if (_match([TokenType.kwConst])) {
        isStatic = true;
        scanning = true;
      }
    }

    // البنّاء
    if (_match([TokenType.kwCtor])) {
      final ctorToken = _previous;
      final params = _parameters();
      final body = _block();
      methods.add(MethodDecl(
        name: ctorToken,
        data: FunctionData(ctorToken, params, body),
        params: params,
        isConstructor: true,
      ));
      return;
    }

    // طريقة (دالة عضو)
    if (_match([TokenType.kwFun])) {
      final name =
          _consume(TokenType.identifier, 'توقّعت اسم الدالة العضو');
      final params = _parameters();
      if (isAbstractMethod) {
        _consume(TokenType.semicolon,
            'توقّعت «؛» بعد تصريح الدالة المجردة (الدوال المجردة بلا جسم)');
        methods.add(MethodDecl(
            name: name,
            params: params,
            isPrivate: isPrivate,
            isStatic: isStatic,
            isAbstract: true));
      } else {
        final body = _block();
        methods.add(MethodDecl(
          name: name,
          data: FunctionData(name, params, body),
          params: params,
          isPrivate: isPrivate,
          isStatic: isStatic,
        ));
      }
      return;
    }

    // حقل
    final name = _consume(TokenType.identifier,
        'توقّعت اسم عضو في الصنف (حقل أو «دالة» أو «بناء»)');
    Expr? initializer;
    if (_match([TokenType.equal])) {
      initializer = _expression();
    }
    _consume(TokenType.semicolon, 'توقّعت «؛» بعد تصريح الحقل');
    fields.add(FieldDecl(name, initializer,
        isPrivate: isPrivate, isStatic: isStatic));
  }

  List<Token> _parameters() {
    _consume(TokenType.leftParen, 'توقّعت «(»');
    final params = <Token>[];
    if (!_check(TokenType.rightParen)) {
      do {
        params.add(
            _consume(TokenType.identifier, 'توقّعت اسم معامل في القائمة'));
      } while (_match([TokenType.comma]));
    }
    _consume(TokenType.rightParen, 'توقّعت «)» بعد قائمة المعاملات');
    return params;
  }

  Stmt _functionDeclaration() {
    final name = _consume(TokenType.identifier, 'توقّعت اسم الدالة');
    final params = _parameters();
    final body = _block();
    return FunDeclStmt(FunctionData(name, params, body));
  }

  Stmt _varDeclaration({required bool isConst}) {
    final name = _consume(TokenType.identifier,
        isConst ? 'توقّعت اسم الثابت بعد «ثابت»' : 'توقّعت اسم المتغير بعد «متغير»');
    Expr? initializer;
    if (_match([TokenType.equal])) {
      initializer = _expression();
    } else if (isConst) {
      throw LughaError.at(name, 'الثابت «${name.lexeme}» يجب أن يُعطى قيمة عند تصريحه');
    }
    _consume(TokenType.semicolon, 'توقّعت «؛» بعد التصريح');
    return VarDeclStmt(name, initializer, isConst: isConst);
  }

  List<Stmt> _block() {
    _consume(TokenType.leftBrace, 'توقّعت «{»');
    final statements = <Stmt>[];
    while (!_check(TokenType.rightBrace) && !_isAtEnd) {
      statements.add(_declaration());
    }
    _consume(TokenType.rightBrace, 'توقّعت «}» بعد الكتلة');
    return statements;
  }

  // ---------- العبارات ----------

  Stmt _statement() {
    if (_match([TokenType.kwIf])) return _ifStatement();
    if (_match([TokenType.kwWhile])) return _whileStatement();
    if (_match([TokenType.kwRepeat])) return _repeatStatement();
    if (_match([TokenType.kwForEach])) return _forEachStatement();
    if (_match([TokenType.kwReturn])) return _returnStatement();
    if (_check(TokenType.leftBrace)) return BlockStmt(_block());
    final expr = _expression();
    _consume(TokenType.semicolon, 'توقّعت «؛» بعد التعبير');
    return ExprStmt(expr);
  }

  Stmt _ifStatement() {
    _consume(TokenType.leftParen, 'توقّعت «(» بعد «إذا»');
    final condition = _expression();
    _consume(TokenType.rightParen, 'توقّعت «)» بعد شرط «إذا»');
    final thenBranch = _statement();
    Stmt? elseBranch;
    if (_match([TokenType.kwElse])) {
      if (_match([TokenType.kwIf])) {
        elseBranch = _ifStatement();
      } else {
        elseBranch = _statement();
      }
    }
    return IfStmt(condition, thenBranch, elseBranch);
  }

  Stmt _whileStatement() {
    _consume(TokenType.leftParen, 'توقّعت «(» بعد «طالما»');
    final condition = _expression();
    _consume(TokenType.rightParen, 'توقّعت «)» بعد شرط «طالما»');
    return WhileStmt(condition, _statement());
  }

  Stmt _repeatStatement() {
    final keyword = _previous;
    final count = _expression();
    _match([TokenType.kwTimes]); // كلمة «مرات» اختيارية
    return RepeatStmt(count, _statement(), keyword);
  }

  Stmt _forEachStatement() {
    final variable =
        _consume(TokenType.identifier, 'توقّعت اسم متغير الحلقة بعد «لكل»');
    _consume(TokenType.kwIn, 'توقّعت كلمة «في» بعد متغير الحلقة');
    final iterable = _expression();
    return ForEachStmt(variable, iterable, _statement());
  }

  Stmt _returnStatement() {
    final keyword = _previous;
    Expr? value;
    if (!_check(TokenType.semicolon)) {
      value = _expression();
    }
    _consume(TokenType.semicolon, 'توقّعت «؛» بعد عبارة «أرجع»');
    return ReturnStmt(keyword, value);
  }

  // ---------- التعابير ----------

  Expr _expression() => _assignment();

  Expr _assignment() {
    final expr = _logicOr();
    if (_match([TokenType.equal])) {
      final equals = _previous;
      final value = _assignment();
      if (expr is VariableExpr) return AssignExpr(expr.name, value);
      if (expr is GetExpr) return SetExpr(expr.object, expr.name, value);
      if (expr is IndexExpr) {
        return SetIndexExpr(expr.object, expr.index, expr.bracket, value);
      }
      throw LughaError.at(equals, 'هدف الإسناد غير صالح');
    }
    return expr;
  }

  Expr _logicOr() {
    var expr = _logicAnd();
    while (_match([TokenType.kwOr])) {
      final op = _previous;
      final right = _logicAnd();
      expr = LogicalExpr(expr, op, right);
    }
    return expr;
  }

  Expr _logicAnd() {
    var expr = _equality();
    while (_match([TokenType.kwAnd])) {
      final op = _previous;
      final right = _equality();
      expr = LogicalExpr(expr, op, right);
    }
    return expr;
  }

  Expr _equality() {
    var expr = _comparison();
    while (_match([TokenType.equalEqual, TokenType.bangEqual])) {
      final op = _previous;
      final right = _comparison();
      expr = BinaryExpr(expr, op, right);
    }
    return expr;
  }

  Expr _comparison() {
    var expr = _term();
    while (_match([
      TokenType.greater,
      TokenType.greaterEqual,
      TokenType.less,
      TokenType.lessEqual
    ])) {
      final op = _previous;
      final right = _term();
      expr = BinaryExpr(expr, op, right);
    }
    return expr;
  }

  Expr _term() {
    var expr = _factor();
    while (_match([TokenType.plus, TokenType.minus])) {
      final op = _previous;
      final right = _factor();
      expr = BinaryExpr(expr, op, right);
    }
    return expr;
  }

  Expr _factor() {
    var expr = _unary();
    while (_match([TokenType.star, TokenType.slash, TokenType.percent])) {
      final op = _previous;
      final right = _unary();
      expr = BinaryExpr(expr, op, right);
    }
    return expr;
  }

  Expr _unary() {
    if (_match([TokenType.minus, TokenType.kwNot])) {
      final op = _previous;
      return UnaryExpr(op, _unary());
    }
    return _call();
  }

  Expr _call() {
    var expr = _primary();
    while (true) {
      if (_match([TokenType.leftParen])) {
        expr = _finishCall(expr);
      } else if (_match([TokenType.dot])) {
        final Token name;
        if (_check(TokenType.kwCtor)) {
          name = _advance(); // يسمح بـ الأب.بناء(...)
        } else {
          name = _consume(
              TokenType.identifier, 'توقّعت اسم العضو بعد النقطة');
        }
        expr = GetExpr(expr, name);
      } else if (_match([TokenType.leftBracket])) {
        final bracket = _previous;
        final index = _expression();
        _consume(TokenType.rightBracket, 'توقّعت «]» بعد الفهرس');
        expr = IndexExpr(expr, index, bracket);
      } else {
        break;
      }
    }
    return expr;
  }

  Expr _finishCall(Expr callee) {
    final arguments = <Expr>[];
    if (!_check(TokenType.rightParen)) {
      do {
        arguments.add(_expression());
      } while (_match([TokenType.comma]));
    }
    final paren =
        _consume(TokenType.rightParen, 'توقّعت «)» بعد قائمة الوسائط');
    return CallExpr(callee, paren, arguments);
  }

  Expr _primary() {
    if (_match([TokenType.kwFalse])) return const LiteralExpr(false);
    if (_match([TokenType.kwTrue])) return const LiteralExpr(true);
    if (_match([TokenType.kwNil])) return const LiteralExpr(null);
    if (_match([TokenType.number, TokenType.string])) {
      return LiteralExpr(_previous.literal);
    }
    if (_match([TokenType.kwThis])) return ThisExpr(_previous);
    if (_match([TokenType.kwSuper])) return SuperExpr(_previous);
    if (_match([TokenType.identifier])) return VariableExpr(_previous);
    if (_match([TokenType.leftParen])) {
      final expr = _expression();
      _consume(TokenType.rightParen, 'توقّعت «)» بعد التعبير');
      return GroupingExpr(expr);
    }
    if (_match([TokenType.leftBracket])) {
      final elements = <Expr>[];
      if (!_check(TokenType.rightBracket)) {
        do {
          elements.add(_expression());
        } while (_match([TokenType.comma]));
      }
      _consume(TokenType.rightBracket, 'توقّعت «]» بعد عناصر القائمة');
      return ListExpr(elements);
    }
    if (_match([TokenType.leftBrace])) {
      final keys = <Expr>[];
      final values = <Expr>[];
      if (!_check(TokenType.rightBrace)) {
        do {
          keys.add(_expression());
          _consume(TokenType.colon, 'توقّعت «:» بين مفتاح القاموس وقيمته');
          values.add(_expression());
        } while (_match([TokenType.comma]));
      }
      _consume(TokenType.rightBrace, 'توقّعت «}» بعد أزواج القاموس');
      return MapExpr(keys, values);
    }
    throw LughaError.at(_peek, 'توقّعت تعبيراً');
  }
}
