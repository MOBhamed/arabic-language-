import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lugha/lugha.dart';

import 'examples.dart';
import 'highlighter.dart';
import 'store.dart';

/// شاشة المحرر: كتابة برامج اللغة وتشغيلها بالمفسّر المضمّن.
class EditorPage extends StatefulWidget {
  final double fontSize;
  final bool darkMode;
  final ValueChanged<double> onFontSizeChanged;
  final ValueChanged<bool> onDarkModeChanged;

  const EditorPage({
    super.key,
    required this.fontSize,
    required this.darkMode,
    required this.onFontSizeChanged,
    required this.onDarkModeChanged,
  });

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _OutputLine {
  final String text;
  final bool isError;
  const _OutputLine(this.text, {this.isError = false});
}

class _EditorPageState extends State<EditorPage> {
  final AppStore _store = AppStore();
  final HighlightingController _code = HighlightingController();
  final TextEditingController _inputs = TextEditingController();
  final ScrollController _consoleScroll = ScrollController();

  List<SavedProgram> _programs = [];
  SavedProgram? _current;
  bool _loaded = false;
  bool _loadingIntoEditor = false;
  Timer? _saveTimer;

  List<_OutputLine> _output = const [];
  String _status = '';

  @override
  void initState() {
    super.initState();
    _code.darkMode = widget.darkMode;
    _code.addListener(_onCodeChanged);
    _init();
  }

  @override
  void didUpdateWidget(EditorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // المُعدِّل في وحدة التحكم يُشعر المحرر لإعادة التلوين بألوان المظهر.
    _code.darkMode = widget.darkMode;
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _code.removeListener(_onCodeChanged);
    _code.dispose();
    _inputs.dispose();
    _consoleScroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final programs = await _store.loadPrograms();
    final currentId = await _store.loadCurrentId();
    if (!mounted) return;
    if (programs.isEmpty) {
      final first = SavedProgram(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: 'برنامجي الأول',
        code: kWelcomeProgram,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      programs.add(first);
      await _store.savePrograms(programs);
    }
    final current = programs.firstWhere(
      (p) => p.id == currentId,
      orElse: () => programs.first,
    );
    setState(() {
      _programs = programs;
      _loaded = true;
    });
    _select(current, save: false);
  }

  void _select(SavedProgram program, {bool save = true}) {
    _loadingIntoEditor = true;
    _current = program;
    _code.text = program.code;
    _code.selection = const TextSelection.collapsed(offset: 0);
    _loadingIntoEditor = false;
    if (save) _store.saveCurrentId(program.id);
    setState(() {});
  }

  void _onCodeChanged() {
    if (_loadingIntoEditor || !_loaded) return;
    final current = _current;
    if (current == null) return;
    current.code = _code.text;
    current.updatedAt = DateTime.now().millisecondsSinceEpoch;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), () {
      _store.savePrograms(_programs);
    });
    setState(() {}); // تحديث عدّاد الأسطر وعرض المحرر
  }

  // ─── إدارة البرامج ────────────────────────────────────────────────

  void _newProgram() {
    final program = SavedProgram(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: 'برنامج جديد ${_programs.length + 1}',
      code: '// برنامج جديد\nاطبع("مرحبا!")؛\n',
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    setState(() => _programs = [..._programs, program]);
    _store.savePrograms(_programs);
    _select(program);
  }

  void _loadExample(ExampleProgram example) {
    final program = SavedProgram(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: example.name,
      code: example.code,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    setState(() => _programs = [..._programs, program]);
    _store.savePrograms(_programs);
    _select(program);
    _clearOutput();
  }

  Future<void> _rename(SavedProgram program) async {
    final controller = TextEditingController(text: program.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إعادة تسمية البرنامج'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'اسم البرنامج'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      setState(() => program.name = newName);
      await _store.savePrograms(_programs);
    }
  }

  Future<void> _delete(SavedProgram program) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف البرنامج'),
        content: Text('هل تريد حذف «${program.name}» نهائياً؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final remaining = _programs.where((p) => p.id != program.id).toList();
    setState(() => _programs = remaining);
    await _store.savePrograms(remaining);
    if (_current?.id == program.id) {
      if (remaining.isEmpty) {
        _newProgram();
      } else {
        _select(remaining.first);
      }
    }
  }

  // ─── التشغيل ──────────────────────────────────────────────────────

  void _run() {
    FocusScope.of(context).unfocus();
    // مزوّد الإدخال متزامن (String? Function()) بحسب واجهة المحرّك،
    // لذلك نستهلك أسطر «مدخلات اقرأ» المعدّة قبل التشغيل بالترتيب.
    final queuedInputs = _inputs.text.isEmpty
        ? <String>[]
        : _inputs.text.split('\n');
    if (queuedInputs.isNotEmpty && queuedInputs.last.isEmpty) {
      queuedInputs.removeLast(); // سطر أخير فارغ ناتج عن إدخال أخير
    }
    var inputIndex = 0;
    final lines = <_OutputLine>[];

    final engine = LughaEngine(
      output: (line) => lines.add(_OutputLine(line)),
      input: () {
        if (inputIndex < queuedInputs.length) {
          final value = queuedInputs[inputIndex++];
          lines.add(_OutputLine('⌨ إدخال: $value'));
          return value;
        }
        return null;
      },
    );

    final stopwatch = Stopwatch()..start();
    try {
      engine.run(_code.text);
      lines.add(const _OutputLine('— انتهى التنفيذ بنجاح —'));
    } on LughaError catch (e) {
      // رسالة الخطأ عربية أصلاً من نواة اللغة، مع رقم السطر والعمود.
      lines.add(_OutputLine(e.toString(), isError: true));
    } catch (e) {
      lines.add(_OutputLine('خطأ غير متوقع: $e', isError: true));
    }
    stopwatch.stop();

    setState(() {
      _output = lines;
      _status = 'استغرق التنفيذ ${stopwatch.elapsedMilliseconds} مللي ثانية';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_consoleScroll.hasClients) {
        _consoleScroll.jumpTo(_consoleScroll.position.maxScrollExtent);
      }
    });
  }

  void _clearOutput() => setState(() {
        _output = const [];
        _status = '';
      });

  // ─── واجهات القوائم ───────────────────────────────────────────────

  void _showExamples() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('أمثلة جاهزة — تُنسخ إلى برامجك عند فتحها',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            for (final example in kExamples)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(example.name),
                onTap: () {
                  Navigator.pop(context);
                  _loadExample(example);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showPrograms() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Text('برامجي المحفوظة',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _newProgram();
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('جديد'),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final program in _programs)
                      ListTile(
                        leading: Icon(
                          program.id == _current?.id
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                        ),
                        title: Text(program.name),
                        subtitle: Text(
                          '${program.code.split('\n').length} سطراً',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            Navigator.pop(context);
                            if (value == 'rename') _rename(program);
                            if (value == 'delete') _delete(program);
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                                value: 'rename', child: Text('إعادة تسمية')),
                            PopupMenuItem(
                                value: 'delete', child: Text('حذف')),
                          ],
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _select(program);
                          _clearOutput();
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _showSettings() {
    var fontSize = widget.fontSize;
    var dark = widget.darkMode;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('الإعدادات'),
        content: StatefulBuilder(
          builder: (context, setDialogState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('المظهر الداكن'),
                value: dark,
                onChanged: (value) {
                  setDialogState(() => dark = value);
                  widget.onDarkModeChanged(value);
                },
              ),
              ListTile(
                title: Text(
                    'حجم خط المحرر: ${fontSize.toStringAsFixed(0)}'),
                subtitle: Slider(
                  value: fontSize,
                  min: 12,
                  max: 26,
                  divisions: 14,
                  onChanged: (value) {
                    setDialogState(() => fontSize = value);
                    widget.onFontSizeChanged(value);
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  // ─── البناء ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('محرر اللغة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_stories),
            tooltip: 'الأمثلة',
            onPressed: _showExamples,
          ),
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'برامجي',
            onPressed: _showPrograms,
          ),
          IconButton(
            icon: const Icon(Icons.note_add_outlined),
            tooltip: 'برنامج جديد',
            onPressed: _newProgram,
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'الإعدادات',
            onPressed: _showSettings,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // شريط اسم البرنامج الحالي
          Container(
            color: theme.colorScheme.surfaceContainerHighest,
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.code, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _current?.name ?? '',
                    style: theme.textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text('يُحفظ تلقائياً',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.hintColor)),
              ],
            ),
          ),
          // المحرر
          Expanded(flex: 5, child: _buildEditor(theme)),
          const Divider(height: 1),
          // لوحة مدخلات اقرأ
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              controller: _inputs,
              maxLines: 2,
              minLines: 1,
              decoration: const InputDecoration(
                labelText: 'مدخلات «اقرأ» — سطر لكل إدخال، تُستهلك بالترتيب',
                prefixIcon: Icon(Icons.keyboard_outlined),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          // زر التشغيل
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _run,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('تشغيل'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _clearOutput,
                  child: const Text('مسح الإخراج'),
                ),
              ],
            ),
          ),
          if (_status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_status,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.hintColor)),
            ),
          // وحدة الإخراج
          Expanded(flex: 3, child: _buildConsole(theme)),
        ],
      ),
    );
  }

  Widget _buildEditor(ThemeData theme) {
    final fontSize = widget.fontSize;
    final codeStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: fontSize,
      height: 1.5,
    );
    final text = _code.text;
    final lineCount = '\n'.allMatches(text).length + 1;
    final numbers = List.generate(lineCount, (i) => '${i + 1}').join('\n');
    // عرض منطقة الكود بحسب أطول سطر (تقدير أحادي المسافة) مع حد أدنى
    // يساوي عرض الشاشة المتاح.
    final longest = text
        .split('\n')
        .fold<int>(0, (max, line) => line.length > max ? line.length : max);
    return Container(
      color: widget.darkMode
          ? const Color(0xFF1E1E1E)
          : const Color(0xFFFAFAFA),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gutterWidth = 44.0;
          final viewportWidth = constraints.maxWidth - gutterWidth;
          // عرض محتوى الكود بحسب أطول سطر (تقدير أحادي المسافة)،
          // وبحد أدنى يساوي عرض مساحة العرض المتاحة.
          final contentWidth =
              (longest * fontSize * 0.62 + 48).clamp(viewportWidth, 100000.0);
          return SingleChildScrollView(
            // تمرير عمودي واحد مشترك بين المزراب والكود فيبقيان متزامنين.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // مزراب أرقام الأسطر
                Container(
                  width: gutterWidth,
                  padding: const EdgeInsets.only(top: 12, left: 6, right: 6),
                  alignment: Alignment.topLeft,
                  child: Text(
                    numbers,
                    textAlign: TextAlign.left,
                    style: codeStyle.copyWith(color: theme.hintColor),
                    strutStyle: StrutStyle(
                      fontSize: fontSize,
                      height: 1.5,
                      forceStrutHeight: true,
                    ),
                  ),
                ),
                // منطقة الكود: تمرير أفقي مستقل للأسطر الطويلة
                SizedBox(
                  width: viewportWidth,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: contentWidth,
                      child: TextField(
                        controller: _code,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.start,
                        style: codeStyle,
                        strutStyle: StrutStyle(
                          fontSize: fontSize,
                          height: 1.5,
                          forceStrutHeight: true,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.only(
                              top: 12, bottom: 24, left: 12, right: 12),
                          hintText: 'اكتب برنامجك هنا…',
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildConsole(ThemeData theme) {
    return Container(
      width: double.infinity,
      color: widget.darkMode
          ? const Color(0xFF111111)
          : const Color(0xFFF0F0F0),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('الإخراج',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Expanded(
            child: _output.isEmpty
                ? Text(
                    'اضغط «تشغيل» لتنفيذ برنامجك، وستظهر النتائج هنا.',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.hintColor),
                  )
                : SingleChildScrollView(
                    controller: _consoleScroll,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final line in _output)
                          SelectableText(
                            line.text,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 14,
                              height: 1.5,
                              color: line.isError
                                  ? Colors.redAccent
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
