import 'errors.dart';
import 'token.dart';

/// المحلّل اللفظي: يحوّل نص المصدر العربي إلى سلسلة رموز (Tokens).
///
/// قرارات تصميمية (انظر DESIGN.md):
/// - المعرّفات قد تكون عربية أو لاتينية، وتُحذف منها علامات التشكيل.
/// - مطابقة الكلمات المفتاحية متسامحة مع الهمزات (إذا = اذا، الأب = الاب).
/// - الأرقام تقبل الأرقام الغربية (0-9) والمشرقية (٠-٩).
/// - الفاصلة العشرية «.» أو «٫».
/// - التعليقات: // لنهاية السطر، و /* */ للكتل، و # لنهاية السطر.
class Lexer {
  final List<int> _runes;
  final List<Token> _tokens = [];
  int _start = 0;
  int _current = 0;
  int _line = 1;
  int _lineStart = 0; // مؤشر بداية السطر الحالي لحساب العمود

  Lexer(String source) : _runes = source.runes.toList();

  static const Map<String, TokenType> _keywords = {
    'متغير': TokenType.kwVar,
    'ثابت': TokenType.kwConst,
    'اذا': TokenType.kwIf,
    'والا': TokenType.kwElse,
    'الا': TokenType.kwElse,
    'طالما': TokenType.kwWhile,
    'كرر': TokenType.kwRepeat,
    'مرات': TokenType.kwTimes,
    'لكل': TokenType.kwForEach,
    'في': TokenType.kwIn,
    'دالة': TokenType.kwFun,
    'ارجع': TokenType.kwReturn,
    'صنف': TokenType.kwClass,
    'يرث': TokenType.kwInherits,
    'مجرد': TokenType.kwAbstract,
    'خاص': TokenType.kwPrivate,
    'عام': TokenType.kwPublic,
    'هذا': TokenType.kwThis,
    'الاب': TokenType.kwSuper,
    'بناء': TokenType.kwCtor,
    'صح': TokenType.kwTrue,
    'خطا': TokenType.kwFalse,
    'عدم': TokenType.kwNil,
    'و': TokenType.kwAnd,
    'او': TokenType.kwOr,
    'ليس': TokenType.kwNot,
  };

  List<Token> scanTokens() {
    while (!_isAtEnd) {
      _start = _current;
      _scanToken();
    }
    _tokens.add(Token(TokenType.eof, '', null, _line, _column));
    return _tokens;
  }

  int get _column => _current - _lineStart + 1;
  bool get _isAtEnd => _current >= _runes.length;
  int get _peek => _isAtEnd ? 0 : _runes[_current];
  int get _peekNext => _current + 1 >= _runes.length ? 0 : _runes[_current + 1];

  int _advance() => _runes[_current++];

  bool _match(int expected) {
    if (_isAtEnd || _runes[_current] != expected) return false;
    _current++;
    return true;
  }

  void _addToken(TokenType type, [Object? literal]) {
    final text = String.fromCharCodes(_runes.sublist(_start, _current));
    _tokens.add(
        Token(type, text, literal, _line, _start - _lineStart + 1));
  }

  void _scanToken() {
    final c = _advance();
    switch (c) {
      case 0x28: // (
        _addToken(TokenType.leftParen);
        break;
      case 0x29: // )
        _addToken(TokenType.rightParen);
        break;
      case 0x7B: // {
        _addToken(TokenType.leftBrace);
        break;
      case 0x7D: // }
        _addToken(TokenType.rightBrace);
        break;
      case 0x5B: // [
        _addToken(TokenType.leftBracket);
        break;
      case 0x5D: // ]
        _addToken(TokenType.rightBracket);
        break;
      case 0x2C: // ,
      case 0x60C: // ،
        _addToken(TokenType.comma);
        break;
      case 0x3A: // :
        _addToken(TokenType.colon);
        break;
      case 0x3B: // ;
      case 0x61B: // ؛
        _addToken(TokenType.semicolon);
        break;
      case 0x2E: // .
        _addToken(TokenType.dot);
        break;
      case 0x2B: // +
        _addToken(TokenType.plus);
        break;
      case 0x2D: // -
        _addToken(TokenType.minus);
        break;
      case 0x2A: // *
        _addToken(TokenType.star);
        break;
      case 0x25: // %
        _addToken(TokenType.percent);
        break;
      case 0x3D: // =
        _addToken(_match(0x3D) ? TokenType.equalEqual : TokenType.equal);
        break;
      case 0x21: // !
        if (_match(0x3D)) {
          _addToken(TokenType.bangEqual);
        } else {
          throw LughaError('حرف غير متوقع: ! — هل تقصد «!=»؟',
              line: _line, column: _column);
        }
        break;
      case 0x3C: // <
        _addToken(_match(0x3D) ? TokenType.lessEqual : TokenType.less);
        break;
      case 0x3E: // >
        _addToken(_match(0x3D) ? TokenType.greaterEqual : TokenType.greater);
        break;
      case 0x2F: // /
        if (_match(0x2F)) {
          while (_peek != 0x0A && !_isAtEnd) {
            _advance();
          }
        } else if (_match(0x2A)) {
          _blockComment();
        } else {
          _addToken(TokenType.slash);
        }
        break;
      case 0x23: // #
        while (_peek != 0x0A && !_isAtEnd) {
          _advance();
        }
        break;
      case 0x20: // space
      case 0x0D: // \r
      case 0x09: // \t
        break;
      case 0x0A: // \n
        _line++;
        _lineStart = _current;
        break;
      case 0x22: // "
        _string();
        break;
      default:
        if (_isDigit(c)) {
          _number();
        } else if (_isLetter(c)) {
          _identifier();
        } else {
          throw LughaError('حرف غير معروف: «${String.fromCharCode(c)}»',
              line: _line, column: _column);
        }
    }
  }

  void _blockComment() {
    var depth = 1;
    while (depth > 0) {
      if (_isAtEnd) {
        throw LughaError('تعليق كتلة غير مغلق', line: _line, column: _column);
      }
      final c = _advance();
      if (c == 0x0A) {
        _line++;
        _lineStart = _current;
      } else if (c == 0x2F && _peek == 0x2A) {
        _advance();
        depth++;
      } else if (c == 0x2A && _peek == 0x2F) {
        _advance();
        depth--;
      }
    }
  }

  void _string() {
    final buffer = StringBuffer();
    while (_peek != 0x22 && !_isAtEnd) {
      final c = _advance();
      if (c == 0x0A) {
        _line++;
        _lineStart = _current;
        buffer.writeCharCode(c);
      } else if (c == 0x5C) {
        // تسلسلات الهروب
        if (_isAtEnd) break;
        final e = _advance();
        switch (e) {
          case 0x6E: // n
            buffer.write('\n');
            break;
          case 0x74: // t
            buffer.write('\t');
            break;
          case 0x22: // "
            buffer.write('"');
            break;
          case 0x5C: // backslash
            buffer.write('\\');
            break;
          default:
            buffer.writeCharCode(e);
        }
      } else {
        buffer.writeCharCode(c);
      }
    }
    if (_isAtEnd) {
      throw LughaError('نص غير مغلق بعلامة تنصيص', line: _line, column: _column);
    }
    _advance(); // علامة التنصيص الختامية
    _addToken(TokenType.string, buffer.toString());
  }

  void _number() {
    final buffer = StringBuffer();
    // الرقم الأول استُهلك سلفاً في _scanToken
    buffer.writeCharCode(_digitValue(_runes[_start]));
    while (_isDigit(_peek)) {
      buffer.writeCharCode(_digitValue(_advance()));
    }
    // الجزء العشري: «.» أو «٫» متبوعة برقم
    if ((_peek == 0x2E || _peek == 0x66B) && _isDigit(_peekNext)) {
      _advance();
      buffer.write('.');
      while (_isDigit(_peek)) {
        buffer.writeCharCode(_digitValue(_advance()));
      }
    }
    _addToken(TokenType.number, double.parse(buffer.toString()));
  }

  void _identifier() {
    while (_isLetter(_peek) || _isDigit(_peek)) {
      _advance();
    }
    final raw = String.fromCharCodes(_runes.sublist(_start, _current));
    final name = _stripDiacritics(raw);
    final keyword = _keywords[_normalizeHamza(name)];
    if (keyword != null) {
      _addToken(keyword);
    } else {
      _tokens.add(Token(TokenType.identifier, name, null, _line,
          _start - _lineStart + 1));
    }
  }

  /// يحذف علامات التشكيل (الفتحة والضمة والشدة...) من الاسم.
  static String _stripDiacritics(String s) {
    final out = StringBuffer();
    for (final r in s.runes) {
      if ((r >= 0x64B && r <= 0x652) || r == 0x670) continue;
      out.writeCharCode(r);
    }
    return out.toString();
  }

  /// يوحّد صور الهمزة لمطابقة الكلمات المفتاحية فقط (إذا = اذا).
  static String _normalizeHamza(String s) => s
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا');

  static bool _isDigit(int r) =>
      (r >= 0x30 && r <= 0x39) || // 0-9
      (r >= 0x660 && r <= 0x669) || // ٠-٩
      (r >= 0x6F0 && r <= 0x6F9); // ۰-۹

  static int _digitValue(int r) {
    if (r >= 0x660 && r <= 0x669) return 0x30 + (r - 0x660);
    if (r >= 0x6F0 && r <= 0x6F9) return 0x30 + (r - 0x6F0);
    return r;
  }

  static bool _isLetter(int r) =>
      (r >= 0x41 && r <= 0x5A) || // A-Z
      (r >= 0x61 && r <= 0x7A) || // a-z
      r == 0x5F || // _
      (r >= 0x620 && r <= 0x64A) || // حروف عربية (تشمل التطويل)
      (r >= 0x66E && r <= 0x6D3) || // حروف عربية ممتدة
      (r >= 0x64B && r <= 0x652) || // تشكيل داخل الاسم
      r == 0x670;
}
