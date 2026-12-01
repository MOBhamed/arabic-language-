import 'token.dart';

/// شجرة الصياغة المجرّدة (AST) — انظر DESIGN.md لقواعد اللغة.

sealed class Expr {
  const Expr();
}

class LiteralExpr extends Expr {
  final Object? value;
  const LiteralExpr(this.value);
}

class VariableExpr extends Expr {
  final Token name;
  const VariableExpr(this.name);
}

class AssignExpr extends Expr {
  final Token name;
  final Expr value;
  const AssignExpr(this.name, this.value);
}

class BinaryExpr extends Expr {
  final Expr left;
  final Token operator;
  final Expr right;
  const BinaryExpr(this.left, this.operator, this.right);
}

class LogicalExpr extends Expr {
  final Expr left;
  final Token operator;
  final Expr right;
  const LogicalExpr(this.left, this.operator, this.right);
}

class UnaryExpr extends Expr {
  final Token operator;
  final Expr right;
  const UnaryExpr(this.operator, this.right);
}

class GroupingExpr extends Expr {
  final Expr inner;
  const GroupingExpr(this.inner);
}

class CallExpr extends Expr {
  final Expr callee;
  final Token paren; // لإسناد الخطأ إلى موقع الاستدعاء
  final List<Expr> arguments;
  const CallExpr(this.callee, this.paren, this.arguments);
}

class GetExpr extends Expr {
  final Expr object;
  final Token name;
  const GetExpr(this.object, this.name);
}

class SetExpr extends Expr {
  final Expr object;
  final Token name;
  final Expr value;
  const SetExpr(this.object, this.name, this.value);
}

class IndexExpr extends Expr {
  final Expr object;
  final Expr index;
  final Token bracket;
  const IndexExpr(this.object, this.index, this.bracket);
}

class SetIndexExpr extends Expr {
  final Expr object;
  final Expr index;
  final Token bracket;
  final Expr value;
  const SetIndexExpr(this.object, this.index, this.bracket, this.value);
}

class ThisExpr extends Expr {
  final Token keyword;
  const ThisExpr(this.keyword);
}

class SuperExpr extends Expr {
  final Token keyword;
  const SuperExpr(this.keyword);
}

class ListExpr extends Expr {
  final List<Expr> elements;
  const ListExpr(this.elements);
}

class MapExpr extends Expr {
  final List<Expr> keys;
  final List<Expr> values;
  const MapExpr(this.keys, this.values);
}

// ---------- العبارات (Statements) ----------

sealed class Stmt {
  const Stmt();
}

class ExprStmt extends Stmt {
  final Expr expression;
  const ExprStmt(this.expression);
}

class VarDeclStmt extends Stmt {
  final Token name;
  final Expr? initializer;
  final bool isConst;
  const VarDeclStmt(this.name, this.initializer, {this.isConst = false});
}

/// بيانات دالة/طريقة مشتركة بين التصريحات.
class FunctionData {
  final Token name;
  final List<Token> params;
  final List<Stmt> body;
  const FunctionData(this.name, this.params, this.body);
}

class FunDeclStmt extends Stmt {
  final FunctionData data;
  const FunDeclStmt(this.data);
}

class IfStmt extends Stmt {
  final Expr condition;
  final Stmt thenBranch;
  final Stmt? elseBranch;
  const IfStmt(this.condition, this.thenBranch, this.elseBranch);
}

class WhileStmt extends Stmt {
  final Expr condition;
  final Stmt body;
  const WhileStmt(this.condition, this.body);
}

class RepeatStmt extends Stmt {
  final Expr count;
  final Stmt body;
  final Token keyword;
  const RepeatStmt(this.count, this.body, this.keyword);
}

class ForEachStmt extends Stmt {
  final Token variable;
  final Expr iterable;
  final Stmt body;
  const ForEachStmt(this.variable, this.iterable, this.body);
}

class BlockStmt extends Stmt {
  final List<Stmt> statements;
  const BlockStmt(this.statements);
}

class ReturnStmt extends Stmt {
  final Token keyword;
  final Expr? value;
  const ReturnStmt(this.keyword, this.value);
}

// ---------- الأصناف ----------

class FieldDecl {
  final Token name;
  final Expr? initializer;
  final bool isPrivate;
  final bool isStatic;
  const FieldDecl(this.name, this.initializer,
      {this.isPrivate = false, this.isStatic = false});
}

class MethodDecl {
  final FunctionData? data; // null عند طريقة مجردة بلا جسم
  final Token name;
  final List<Token> params;
  final bool isPrivate;
  final bool isStatic;
  final bool isAbstract;
  final bool isConstructor;
  const MethodDecl({
    required this.name,
    this.data,
    this.params = const [],
    this.isPrivate = false,
    this.isStatic = false,
    this.isAbstract = false,
    this.isConstructor = false,
  });
}

class ClassDeclStmt extends Stmt {
  final Token name;
  final Token? superclassName;
  final bool isAbstract;
  final List<FieldDecl> fields;
  final List<MethodDecl> methods;
  const ClassDeclStmt(this.name, this.superclassName,
      {this.isAbstract = false,
      this.fields = const [],
      this.methods = const []});
}
