import 'dart:convert';
import 'dart:typed_data';
import 'package:saf/saf.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() => runApp(const VSxxoidApp());

const bg = Color(0xFF1E1E1E);
const panel = Color(0xFF252526);
const edge = Color(0xFF383838);
const blue = Color(0xFF007ACC);
const muted = Color(0xFF9DA3AA);
final ValueNotifier<bool> darkTheme = ValueNotifier<bool>(true);

class VSxxoidApp extends StatelessWidget {
  const VSxxoidApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: darkTheme,
    builder: (context, isDark, _) {
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF5797F5),
        brightness: isDark ? Brightness.dark : Brightness.light,
      );
      return MaterialApp(
        title: 'VSxxoid', debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: isDark ? Brightness.dark : Brightness.light,
          colorScheme: scheme,
          scaffoldBackgroundColor: isDark ? bg : const Color(0xFFF3F5F8),
          useMaterial3: true,
        ),
        home: const IDEHome(),
      );
    },
  );
}

class Doc {
  Doc(this.name, this.text, {this.path, this.parentUri, this.dirty = false});
  final String name;
  final String? path;
  final String? parentUri;
  String text;
  bool dirty;
  String get ext => name.contains('.') ? name.split('.').last.toLowerCase() : 'txt';
}

class SyntaxController extends TextEditingController {
  String language = 'txt';
  static const keywordMap = <String, String>{
    'dart': 'abstract async await break case catch class const continue default do else enum extends false final finally for if import in is late null return static super switch this throw true try var void while',
    'javascript': 'async await break case catch class const continue default delete do else export extends false finally for function if import in let new null return static super switch this throw true try typeof var void while',
    'python': 'and as assert async await break class continue def del elif else except False finally for from if import in is lambda None not or pass raise return True try while with yield',
    'cpp': 'auto bool break case catch char class const continue default delete do double else false float for if int long namespace new nullptr private public return short signed sizeof static struct switch this throw true try unsigned using virtual void while',
    'java': 'abstract boolean break byte case catch char class const continue default do double else enum extends false final finally float for if implements import instanceof int interface long new null private public return short static super switch this throw true try void while',
    'html': 'html head body title meta link script style div span section header footer main nav button input form label p h1 h2 h3 ul li a img',
    'css': 'align-items background border color display flex font-size height justify-content margin padding position width',
  };

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final base = style ?? const TextStyle(fontFamily: 'monospace', fontSize: 13);
    final lang = language == 'js' ? 'javascript' : language;
    final keys = (keywordMap[lang] ?? keywordMap['javascript']!).split(' ').toSet();
    final regex = RegExp(r'//[^\n]*|#[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|\b[A-Za-z_][A-Za-z0-9_]*\b|\b\d+(?:\.\d+)?\b|<\/?[A-Za-z][^>]*>');
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final m in regex.allMatches(text)) {
      if (m.start > cursor) spans.add(TextSpan(text: text.substring(cursor, m.start), style: base));
      final token = m.group(0)!;
      Color c = const Color(0xFFD9E0EA);
      if (token.startsWith('//') || token.startsWith('#') || token.startsWith('/*')) {
        c = const Color(0xFF7F9B83);
      } else if (token.startsWith('"')) {
        c = const Color(0xFFCEAB78);
      } else if (RegExp(r'^\d').hasMatch(token)) {
        c = const Color(0xFFB9A0E5);
      } else if (token.startsWith('<')) {
        c = const Color(0xFF80C6D6);
      } else if (keys.contains(token)) {
        c = const Color(0xFFC792EA);
      }
      spans.add(TextSpan(text: token, style: base.copyWith(color: c)));
      cursor = m.end;
    }
    if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor), style: base));
    return TextSpan(style: base, children: spans);
  }
}

class IDEHome extends StatefulWidget {
  const IDEHome({super.key});
  @override
  State<IDEHome> createState() => _IDEHomeState();
}

class _IDEHomeState extends State<IDEHome> {
  SafDocumentFile? root;
  final saf = Saf();
  final docs = <Doc>[];
  final editor = SyntaxController();
  final ScrollController lineNumbersScroll = ScrollController();
  final terminalInput = TextEditingController();
  final terminalLines = <String>['VSxxoid project console', 'Type help for commands.'];
  final installed = <String>{'HTML & CSS', 'Dart Basics', 'JavaScript Basics', 'Python Pack'};
  final githubClientId = TextEditingController();
  final suggestions = <String>[];
  int active = -1;
  int treeRevision = 0;
  bool explorer = true;
  int navigationIndex = 0;
  bool signedIn = false;
  bool terminal = false;
  bool terminalLarge = false;
  double editorFontSize = 12;
  bool wordWrap = true;
  bool showWhitespace = false;
  bool showSuggestions = false;
  String status = 'Open a project folder';
  Doc? get current => active < 0 || active >= docs.length ? null : docs[active];

  @override
  void dispose() { editor.dispose(); lineNumbersScroll.dispose(); terminalInput.dispose(); githubClientId.dispose(); super.dispose(); }

  String language(String name) {
    switch (name.split('.').last.toLowerCase()) {
      case 'html': case 'htm': return 'html';
      case 'css': return 'css';
      case 'js': return 'javascript';
      case 'ts': return 'typescript';
      case 'dart': return 'dart';
      case 'py': return 'python';
      case 'cpp': case 'cc': case 'h': case 'hpp': return 'cpp';
      case 'java': return 'java';
      default: return 'txt';
    }
  }

  void toast(String value) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));

  Future<void> openProject() async {
    try {
      final directory = await saf.pickDirectory(writePermission: true, persistablePermission: true);
      if (directory == null) return;
      setState(() { root = directory; docs.clear(); active = -1; editor.clear(); treeRevision++; status = 'Project opened: ${directory.name}'; });
    } catch (e) { toast('Folder access failed: $e'); }
  }

  Future<void> openFile(SafDocumentFile file, String parentUri) async {
    try {
      final value = utf8.decode(await saf.readFileBytes(file.uri), allowMalformed: true);
      final found = docs.indexWhere((d) => d.path == file.uri);
      setState(() {
        if (found >= 0) { active = found; docs[found].text = value; }
        else { docs.add(Doc(file.name, value, path: file.uri, parentUri: parentUri)); active = docs.length - 1; }
        editor.language = language(file.name);
        editor.text = current!.text;
        status = 'Opened ${current!.name}';
      });
    } catch (e) { toast('Could not open file: $e'); }
  }

  void selectDoc(int index) {
    setState(() { active = index; editor.language = language(current!.name); editor.text = current!.text; showSuggestions = false; });
  }

  void closeDoc(int index) {
    setState(() {
      docs.removeAt(index);
      if (docs.isEmpty) { active = -1; editor.clear(); }
      else {
        if (active > index) active--;
        if (active >= docs.length) active = docs.length - 1;
        editor.language = language(current!.name);
        editor.text = current!.text;
      }
    });
  }

  Future<void> createItem({required bool folder, SafDocumentFile? parent}) async {
    if (root == null) { toast('Open a project folder first'); return; }
    final input = TextEditingController();
    final name = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      backgroundColor: panel, title: Text(folder ? 'New folder' : 'New file'),
      content: TextField(controller: input, autofocus: true, decoration: InputDecoration(hintText: folder ? 'components' : 'anup.html'),
        onSubmitted: (v) => Navigator.pop(context, v.trim())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, input.text.trim()), child: const Text('Create')),
      ],
    ));
    input.dispose();
    if (name == null || name.isEmpty || name.contains('/') || name.contains(r'\') || name == '.' || name == '..') return;
    final base = parent ?? root!;
    try {
      if (folder) {
        await saf.mkdirp(base.uri, [name]);
      } else {
        final created = await saf.writeFileBytes(base.uri, name, mimeFor(name), Uint8List(0));
        await openFile(created, base.uri);
      }
      setState(() { treeRevision++; status = 'Created $name'; });
    } catch (e) { toast('Create failed: $e'); }
  }

  Future<void> save() async {
    if (current == null) return;
    try {
      final parentUri = current!.parentUri ?? root?.uri;
      if (parentUri == null) { toast('Open a project folder before saving.'); return; }
      await saf.writeFileBytes(parentUri, current!.name, mimeFor(current!.name), Uint8List.fromList(utf8.encode(editor.text)), overwrite: true);
      setState(() { current!.text = editor.text; current!.dirty = false; status = 'Saved'; });
    } catch (e) { toast('Save failed: $e'); }
  }

  void onEdit(String value) {
    if (current == null) return;
    final old = current!.text;
    // Keep the previous line's indentation after Enter.
    if (value.length == old.length + 1 && editor.selection.baseOffset > 0) {
      final caret = editor.selection.baseOffset;
      if (caret <= value.length && value[caret - 1] == '\n') {
        final lineStart = value.lastIndexOf('\n', caret - 2) + 1;
        final previousLine = value.substring(lineStart, caret - 1);
        final indent = RegExp(r'^\\s*').firstMatch(previousLine)?.group(0) ?? '';
        final extra = RegExp(r'[:{\\[]\\s*
    final pos = editor.selection.baseOffset.clamp(0, value.length).toInt();
    final before = value.substring(0, pos);
    final word = RegExp(r'[A-Za-z_][A-Za-z0-9_]*$').stringMatch(before) ?? '';
    const all = ['class', 'const', 'final', 'function', 'return', 'import', 'async', 'await', 'body', 'button', 'document', 'div', 'html', 'head', 'style', 'script', 'Widget', 'StatefulWidget', 'StatelessWidget', 'print', 'public', 'static', 'void', 'int', 'self', 'def', 'elif', 'except', 'lambda', 'yield', 'range', 'enumerate', 'len', 'input', 'str', 'float', 'list', 'dict', 'tuple', 'set', 'super', '__init__', '__name__', 'classmethod', 'property'];
    suggestions
      ..clear()
      ..addAll(word.length < 2 ? [] : all.where((s) => s.toLowerCase().startsWith(word.toLowerCase()) && s != word).take(5));
    setState(() => showSuggestions = suggestions.isNotEmpty);
  }

  List<String> get diagnostics {
    if (current == null) return [];
    final result = <String>[];
    final source = editor.text;
    final stack = <String>[];
    const pairs = {')':'(', ']':'[', '}':'{'};
    for (var i=0;i<source.length;i++) {
      final c=source[i];
      if ('([{'.contains(c)) stack.add(c);
      if (pairs.containsKey(c)) {
        if (stack.isEmpty || stack.removeLast()!=pairs[c]) result.add('Unexpected $c at character ${i+1}');
      }
    }
    for (final c in stack) { result.add('Unclosed $c bracket'); }
    final lines=source.split('\n');
    for (var i=0;i<lines.length;i++) {
      if (lines[i].trimRight()!=lines[i]) result.add('Trailing whitespace on line ${i+1}');
      if (editor.language=='python' && lines[i].trim().startsWith('print ') && !lines[i].trim().startsWith('print(')) result.add('Python 3: use print(...) on line ${i+1}');
    }
    return result;
  }

  void showDiagnostics() {
    final items=diagnostics;
    showModalBottomSheet(context:context,backgroundColor:panel,
      builder:(ctx)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
        ListTile(title:Text('Problems (${items.length})'),trailing:IconButton(icon:const Icon(Icons.close),onPressed:()=>Navigator.pop(ctx))),
        if(items.isEmpty) const Padding(padding:EdgeInsets.all(24),child:Text('No basic editor issues found')),
        ...items.take(60).map((e)=>ListTile(dense:true,leading:const Icon(Icons.warning_amber,color:Colors.orange),title:Text(e,style:const TextStyle(fontSize:12)))),
      ])));
  }

  Future<void> insertPythonSnippet() async {
    const snippets=<String,String>{
      'Print':'print("Hello, world!")',
      'Main guard':'if __name__ == "__main__":\n    main()',
      'Function':'def function_name():\n    pass',
      'Class':'class MyClass:\n    def __init__(self):\n        pass',
      'For loop':'for item in items:\n    print(item)',
      'Try / except':'try:\n    pass\nexcept Exception as error:\n    print(error)',
      'Read text file':'from pathlib import Path\ntext = Path("file.txt").read_text(encoding="utf-8")',
    };
    final value=await showModalBottomSheet<String>(context:context,backgroundColor:panel,
      builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:snippets.entries.map((e)=>ListTile(
        title:Text(e.key),subtitle:Text(e.value,maxLines:2,overflow:TextOverflow.ellipsis),
        onTap:()=>Navigator.pop(ctx,e.value))).toList())));
    if(value!=null) insertText(value);
  }

  void applySuggestion(String word) {
    final value = editor.text;
    final pos = editor.selection.baseOffset.clamp(0, value.length);
    final before = value.substring(0, pos);
    final typed = RegExp(r'[A-Za-z_][A-Za-z0-9_]*$').stringMatch(before) ?? '';
    final start = pos - typed.length;
    editor.value = TextEditingValue(text: value.replaceRange(start, pos, word),
      selection: TextSelection.collapsed(offset: start + word.length));
    onEdit(editor.text);
  }


  Future<void> searchReplace() async {
    if (current == null) { toast('Open a file first'); return; }
    final find = TextEditingController();
    final replace = TextEditingController();
    await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Find and replace'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: find, autofocus: true, decoration: const InputDecoration(labelText: 'Find')),
        const SizedBox(height: 8),
        TextField(controller: replace, decoration: const InputDecoration(labelText: 'Replace with')),
      ]),
      actions: [
        TextButton(onPressed: () {
          final q = find.text;
          if (q.isEmpty) return;
          final start = editor.selection.baseOffset.clamp(0, editor.text.length);
          var index = editor.text.indexOf(q, start);
          if (index < 0) index = editor.text.indexOf(q);
          if (index < 0) { toast('No match found'); return; }
          editor.selection = TextSelection(baseOffset: index, extentOffset: index + q.length);
          Navigator.pop(dialogContext);
        }, child: const Text('Find next')),
        TextButton(onPressed: () {
          final q = find.text;
          if (q.isEmpty) return;
          final updated = editor.text.replaceAll(q, replace.text);
          editor.value = TextEditingValue(text: updated, selection: TextSelection.collapsed(offset: updated.length));
          onEdit(updated);
          Navigator.pop(dialogContext);
        }, child: const Text('Replace all')),
        FilledButton(onPressed: () {
          final q = find.text;
          final sel = editor.selection;
          if (q.isNotEmpty && sel.start >= 0 && sel.end <= editor.text.length && editor.text.substring(sel.start, sel.end) == q) {
            editor.value = TextEditingValue(text: editor.text.replaceRange(sel.start, sel.end, replace.text),
              selection: TextSelection.collapsed(offset: sel.start + replace.text.length));
            onEdit(editor.text);
          }
          Navigator.pop(dialogContext);
        }, child: const Text('Replace')),
      ],
    ));
    find.dispose();
    replace.dispose();
  }

  Future<void> goToLine() async {
    if (current == null) return;
    final input = TextEditingController();
    final line = await showDialog<int>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Go to line'),
      content: TextField(controller: input, autofocus: true, keyboardType: TextInputType.number,
        decoration: const InputDecoration(hintText: 'Line number'),
        onSubmitted: (_) => Navigator.pop(dialogContext, int.tryParse(input.text))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, int.tryParse(input.text)), child: const Text('Go')),
      ],
    ));
    input.dispose();
    if (line == null || line < 1) return;
    final lines = editor.text.split('\n');
    final target = (line - 1).clamp(0, lines.length - 1);
    final offset = lines.take(target).fold<int>(0, (sum, item) => sum + item.length + 1);
    editor.selection = TextSelection.collapsed(offset: offset.clamp(0, editor.text.length));
    toast('Line ${target + 1} of ${lines.length}');
  }

  Future<void> editorSettings() async {
    await showModalBottomSheet<void>(context: context, backgroundColor: panel, isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheet) => SafeArea(
        child: Padding(padding: const EdgeInsets.all(18), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Editor settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 18),
          Row(children: [const Expanded(child: Text('Font size')), Text('${editorFontSize.toStringAsFixed(0)} px')]),
          Slider(value: editorFontSize, min: 10, max: 22, divisions: 12,
            onChanged: (v) { setSheet(() => editorFontSize = v); setState(() {}); }),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Word wrap'), value: wordWrap,
            onChanged: (v) { setSheet(() => wordWrap = v); setState(() {}); }),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Dark theme'), value: darkTheme.value,
            onChanged: (v) { darkTheme.value = v; setSheet(() {}); }),
          const SizedBox(height: 8),
        ])),
      )),
    );
  }

  void insertText(String value) {
    final selection = editor.selection;
    final start = selection.start.clamp(0, editor.text.length);
    final end = selection.end.clamp(start, editor.text.length);
    final updated = editor.text.replaceRange(start, end, value);
    editor.value = TextEditingValue(text: updated, selection: TextSelection.collapsed(offset: start + value.length));
    onEdit(updated);
  }

  Future<void> runHtml() async {
    if (current == null || !['html', 'htm'].contains(current!.ext)) {
      toast('HTML preview works with .html files. Other languages need their own runtime.');
      return;
    }
    final web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..loadHtmlString(editor.text);
    if (!mounted) return;
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: panel,
      builder: (context) => SizedBox(height: MediaQuery.of(context).size.height * .85,
        child: Column(children: [
          ListTile(title: const Text('HTML Preview'), trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
          Expanded(child: WebViewWidget(controller: web)),
        ])));
  }

  Future<void> itemMenu(SafDocumentFile entity, SafDocumentFile parent) async {
    final action = await showModalBottomSheet<String>(context: context, backgroundColor: panel,
      builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.note_add), title: const Text('New file here'), onTap: () => Navigator.pop(context, 'file')),
        ListTile(leading: const Icon(Icons.create_new_folder), title: const Text('New folder here'), onTap: () => Navigator.pop(context, 'folder')),
        ListTile(leading: const Icon(Icons.drive_file_rename_outline), title: const Text('Rename'), onTap: () => Navigator.pop(context, 'rename')),
        ListTile(leading: const Icon(Icons.delete_outline, color: Colors.redAccent), title: const Text('Delete'), onTap: () => Navigator.pop(context, 'delete')),
      ])));
    if (action == 'file') return createItem(folder: false, parent: entity.isDir ? entity : parent);
    if (action == 'folder') return createItem(folder: true, parent: entity.isDir ? entity : parent);
    if (action == 'rename') return renameItem(entity);
    if (action == 'delete') return deleteItem(entity);
  }

  Future<void> renameItem(SafDocumentFile entity) async {
    final old = entity.name;
    final input = TextEditingController(text: old);
    final name = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      backgroundColor: panel, title: const Text('Rename'), content: TextField(controller: input, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, input.text.trim()), child: const Text('Rename')),
      ]));
    input.dispose();
    if (name == null || name.isEmpty || name.contains('/') || name.contains(r'\')) return;
    try {
      await saf.rename(entity.uri, name);
      setState(() { treeRevision++; status = 'Renamed'; });
    } catch (e) { toast('Rename failed: $e'); }
  }

  Future<void> deleteItem(SafDocumentFile entity) async {
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      backgroundColor: panel, title: const Text('Delete item?'),
      content: Text('Delete ${entity.name}?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
      ]));
    if (yes != true) return;
    try {
      await saf.delete(entity.uri);
      setState(() {
        docs.removeWhere((d) => d.path == entity.uri);
        if (docs.isEmpty) { active = -1; editor.clear(); }
        else if (active >= docs.length) { active = docs.length - 1; editor.text = current!.text; }
        treeRevision++;
        status = 'Deleted';
      });
    } catch (e) { toast('Delete failed: $e'); }
  }

  Future<void> runCommand(String input) async {
    final cmd = input.trim();
    if (cmd.isEmpty) return;
    final parts = cmd.split(RegExp(r'\\s+'));
    final op = parts.first.toLowerCase();
    final arg = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    var out = '';
    try {
      switch (op) {
        case 'help':
          out = 'Commands: pwd, ls, cat <file>, echo <text>, clear, help\\nFile operations use the Android document permission granted for this project.';
          break;
        case 'pwd':
          out = root?.uri ?? 'No project opened';
          break;
        case 'ls':
          out = root == null ? 'No project opened' : (await saf.list(root!.uri)).map((e) => e.name + (e.isDir ? '/' : '')).join('\\n');
          break;
        case 'cat':
          if (root == null || arg.isEmpty || arg.contains('/') || arg.contains(r'\\')) {
            out = 'Usage: cat <file name>';
          } else {
            final file = await saf.child(root!.uri, [arg]);
            out = file == null || file.isDir ? 'File not found' : utf8.decode(await saf.readFileBytes(file.uri), allowMalformed: true);
          }
          break;
        case 'echo':
          out = arg;
          break;
        case 'clear':
          setState(() => terminalLines.clear());
          return;
        default:
          out = 'Unknown command. Type help.';
      }
    } catch (e) { out = 'Error: $e'; }
    if (!mounted) return;
    setState(() { terminalLines.add('> $cmd'); terminalLines.add(out); if (terminalLines.length > 80) terminalLines.removeRange(0, terminalLines.length - 80); });
  }

  Future<void> extensions() async {
    const packs = ['HTML & CSS', 'Dart Basics', 'JavaScript Basics', 'Python Pack', 'C++ Pack', 'Java Pack', 'Minimal Dark Theme'];
    await showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: panel,
      builder: (context) => StatefulBuilder(builder: (context, setSheet) => SizedBox(height: MediaQuery.of(context).size.height * .7,
        child: Column(children: [
          const ListTile(title: Text('Extension Manager'), subtitle: Text('Built-in language and theme packs')),
          const Divider(color: edge),
          Expanded(child: ListView(children: packs.map((p) => SwitchListTile(
            value: installed.contains(p), title: Text(p, style: const TextStyle(fontSize: 13)),
            subtitle: const Text('Enables editor language support and suggestions', style: TextStyle(fontSize: 10, color: muted)),
            onChanged: (v) => setSheet(() { if (v) { installed.add(p); } else { installed.remove(p); } }),
          )).toList())),
          Padding(padding: const EdgeInsets.all(12), child: Text('${installed.length} packs enabled', style: const TextStyle(color: muted))),
        ]))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Column(children: [
      topBar(),
      Expanded(child: Stack(children: [
        Positioned.fill(child: Column(children: [
          if (current != null) tabBar(),
          Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 200), switchInCurve: Curves.easeOut, switchOutCurve: Curves.easeIn, child: current == null ? KeyedSubtree(key: const ValueKey('welcome'), child: welcome()) : KeyedSubtree(key: ValueKey('editor-$active-${current!.name}'), child: editorPane()))),
          if (terminal) terminalPanel(),
        ])),
        if (explorer) ...[
          Positioned.fill(child: GestureDetector(
            onTap: () => setState(() => explorer = false),
            child: Container(color: Colors.black.withValues(alpha: .48)),
          )),
          Positioned(left: 0, top: 0, bottom: 0,
            width: MediaQuery.of(context).size.width * .78,
            child: Material(elevation: 14, color: panel,
              child: navigationPanel())),
        ],
      ])),
      statusBar(),
    ])),
  );

  Widget action(IconData icon, String tip, VoidCallback fn) => IconButton(
    tooltip: tip, onPressed: fn, visualDensity: VisualDensity.compact,
    icon: Icon(icon, size: 18, color: muted));

  Widget topBar() => Container(
    height: 48,
    color: const Color(0xFF202020),
    padding: const EdgeInsets.symmetric(horizontal: 5),
    child: Row(children: [
      action(Icons.menu_rounded, 'Explorer', () => setState(() => explorer = !explorer)),
      Container(width: 1, height: 24, color: edge, margin: const EdgeInsets.symmetric(horizontal: 5)),
      Container(
        width: 27, height: 27,
        decoration: BoxDecoration(color: const Color(0xFF153B5C), borderRadius: BorderRadius.circular(6)),
        child: const Icon(Icons.code_rounded, size: 19, color: Color(0xFF42A5F5)),
      ),
      const SizedBox(width: 8),
      Expanded(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(current?.name ?? 'VSxxoid',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFE6E6E6))),
          Text(root?.name ?? 'Acode-style mobile editor',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9, color: muted)),
        ],
      )),
      action(Icons.search_rounded, 'Find in file', searchReplace),
      action(Icons.save_outlined, 'Save', save),
      PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, color: muted, size: 20),
        color: const Color(0xFF2D2D30),
        onSelected: (value) {
          switch (value) {
            case 'new': createItem(folder: false); break;
            case 'folder': openProject(); break;
            case 'terminal': setState(() => terminal = !terminal); break;
            case 'extensions': extensions(); break;
            case 'theme': darkTheme.value = !darkTheme.value; break;
            case 'run': runHtml(); break;
            case 'settings': editorSettings(); break;
            case 'line': goToLine(); break;
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'new', child: ListTile(leading: Icon(Icons.note_add_outlined), title: Text('New file'))),
          PopupMenuItem(value: 'folder', child: ListTile(leading: Icon(Icons.folder_open), title: Text('Open folder'))),
          PopupMenuItem(value: 'terminal', child: ListTile(leading: Icon(Icons.terminal), title: Text('Terminal'))),
          PopupMenuItem(value: 'run', child: ListTile(leading: Icon(Icons.play_arrow), title: Text('Run / Preview'))),
          PopupMenuItem(value: 'line', child: ListTile(leading: Icon(Icons.format_line_spacing), title: Text('Go to line'))),
          PopupMenuItem(value: 'extensions', child: ListTile(leading: Icon(Icons.extension_outlined), title: Text('Extensions'))),
          PopupMenuItem(value: 'theme', child: ListTile(leading: Icon(Icons.palette_outlined), title: Text('Theme'))),
          PopupMenuItem(value: 'settings', child: ListTile(leading: Icon(Icons.settings_outlined), title: Text('Settings'))),
        ],
      ),
    ]),
  );

  Widget navigationPanel() => Container(
    color: const Color(0xFFF5F6F8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 64, child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _navIcon(Icons.send_outlined, 0, 'Navigation'),
        _navIcon(Icons.folder_outlined, 1, 'Projects'),
        _navIcon(Icons.manage_search, 2, 'Discover'),
        _navIcon(Icons.device_hub_outlined, 3, 'Git'),
        _navIcon(Icons.person_outline, 4, 'Account'),
      ])),
      const Divider(height: 1, color: Color(0xFFDDE1E6)),
      Expanded(child: _navigationContent()),
      Container(height: 54, decoration: const BoxDecoration(
        color: Color(0xFFF5F6F8), border: Border(top: BorderSide(color: Color(0xFFDDE1E6)))),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _bottomNavAction(Icons.search, 'Search', () => searchReplace()),
          _bottomNavAction(Icons.check_box_outlined, 'Select', () => toast('Select files by long-pressing them')),
          _bottomNavAction(Icons.location_on_outlined, 'Location', () => toast('Project location')),
          _bottomNavAction(Icons.swap_vert, 'Sort', () => setState(() => treeRevision++)),
          _bottomNavAction(Icons.note_add_outlined, 'New file', () => createItem(folder: false)),
          _bottomNavAction(Icons.create_new_folder_outlined, 'New folder', () => createItem(folder: true)),
        ])),
    ]),
  );

  Widget _navIcon(IconData icon, int index, String label) => InkWell(
    onTap: () => setState(() => navigationIndex = index),
    child: SizedBox(width: 54, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 25, color: navigationIndex == index ? const Color(0xFF252A31) : const Color(0xFF858C96)),
      const SizedBox(height: 8),
      Container(height: 2, width: 42, color: navigationIndex == index ? const Color(0xFF333941) : Colors.transparent),
    ])),
  );

  Widget _bottomNavAction(IconData icon, String tip, VoidCallback onTap) => IconButton(
    tooltip: tip, onPressed: onTap, icon: Icon(icon, size: 21, color: const Color(0xFF77818D)));

  Widget _navigationContent() {
    if (navigationIndex == 4) return _accountContent();
    if (navigationIndex == 1) return _projectsContent();
    if (navigationIndex == 2) return _simpleNavPage('Discover', Icons.travel_explore, 'Explore tools, themes and community resources');
    if (navigationIndex == 3) return _simpleNavPage('Git', Icons.device_hub_outlined, 'Connect a Git repository to your workspace');
    return _homeNavigationContent();
  }

  Widget _homeNavigationContent() => ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 18), children: [
    Row(children: [const Expanded(child: Text('Navigation', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: Color(0xFF252A31)))),
      IconButton(onPressed: () => showModalBottomSheet(context: context, builder: (_) => const SafeArea(child: ListTile(title: Text('VSxxoid navigation')))), icon: const Icon(Icons.more_horiz, color: Color(0xFF89919B)))]),
    const SizedBox(height: 10),
    Container(padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 8), decoration: BoxDecoration(
      border: Border.all(color: const Color(0xFFDDE1E6)), borderRadius: BorderRadius.circular(12)),
      child: GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 3, mainAxisSpacing: 14, crossAxisSpacing: 8, childAspectRatio: 1.15,
        children: [
          _navTile(Icons.inbox_outlined, 'Projects', () => setState(() => navigationIndex = 1)),
          _navTile(Icons.code, 'Editor', () => setState(() => explorer = false)),
          _navTile(Icons.settings_outlined, 'Settings', editorSettings),
          _navTile(Icons.travel_explore, 'Discover', () => setState(() => navigationIndex = 2)),
          _navTile(Icons.science_outlined, 'My Labs', () => toast('Labs are coming soon')),
          _navTile(Icons.fact_check_outlined, 'Change Log', () => toast('VSxxoid change log')),
        ])),
    const SizedBox(height: 26),
    const Text('Recent', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Color(0xFF252A31))),
    const SizedBox(height: 10),
    if (root != null) _recentProjectTile(root!.name, 'Internal', () => setState(() => navigationIndex = 1)),
    ...['Gyro Controller','Self Drive Car','Memory Match','Hello','132.html','Snake Game','Learning Phase','React'].map((name) =>
      _recentProjectTile(name, 'Recent', () => toast('Open a project folder to browse its files'))),
  ]);

  Widget _navTile(IconData icon, String title, VoidCallback onTap) => InkWell(
    borderRadius: BorderRadius.circular(10), onTap: onTap, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 25, color: const Color(0xFF626D79)), const SizedBox(height: 8),
      Text(title, style: const TextStyle(fontSize: 12, color: Color(0xFF626D79))),
    ]));

  Widget _recentProjectTile(String name, String source, VoidCallback onTap) => InkWell(
    onTap: onTap, child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE2E5E9)))),
      child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: const TextStyle(fontSize: 15, color: Color(0xFF343A40))),
        const SizedBox(height: 5), Text(source, style: const TextStyle(fontSize: 12, color: Color(0xFF8A929C))),
      ])), Text(source == 'Internal' ? 'Internal' : 'External', style: const TextStyle(fontSize: 12, color: Color(0xFF89919B)))])));

  Widget _projectsContent() => ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 18), children: [
    Row(children: [const Expanded(child: Text('Projects', style: TextStyle(fontSize: 20, color: Color(0xFF252A31)))),
      IconButton(onPressed: openProject, icon: const Icon(Icons.create_new_folder_outlined))]),
    if (root == null) ...[
      const SizedBox(height: 90), const Icon(Icons.folder_open_outlined, size: 44, color: Color(0xFF929AA4)),
      const SizedBox(height: 12), const Center(child: Text('No project opened', style: TextStyle(color: Color(0xFF7D8792)))),
      const SizedBox(height: 14), Center(child: FilledButton(onPressed: openProject, child: const Text('Open folder'))),
    ] else ...[
      _recentProjectTile(root!.name, 'Current project', () {}),
      const SizedBox(height: 12),
      FutureBuilder<List<SafDocumentFile>>(future: saf.list(root!.uri), builder: (context, snap) {
        if (!snap.hasData) return const LinearProgressIndicator();
        final files = snap.data!..sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return Column(children: files.map((file) => ListTile(
          dense: true, leading: Icon(file.isDir ? Icons.folder_outlined : _fileIcon(file.name), color: file.isDir ? const Color(0xFFD5A64A) : const Color(0xFF77818D)),
          title: Text(file.name, style: const TextStyle(fontSize: 14, color: Color(0xFF343A40))),
          trailing: const Icon(Icons.more_horiz, color: Color(0xFF89919B)),
          onTap: () => file.isDir ? toast('Folder: ${file.name}') : openFile(file, root!.uri),
          onLongPress: () => itemMenu(file, root!),
        )).toList());
      }),
    ],
  ]);

  IconData _fileIcon(String name) {
    final ext = name.split('.').last.toLowerCase();
    if (['html','htm'].contains(ext)) return Icons.code;
    if (ext == 'py') return Icons.code;
    if (['js','ts'].contains(ext)) return Icons.code;
    if (ext == 'css') return Icons.code;
    return Icons.insert_drive_file_outlined;
  }

  Widget _accountContent() => ListView(padding: const EdgeInsets.fromLTRB(24, 22, 24, 18), children: [
    const Text('Sign In', style: TextStyle(fontSize: 20, color: Color(0xFF252A31))),
    const SizedBox(height: 24),
    const Text('GitHub account connection', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF30343A))),
    const SizedBox(height: 8),
    const Text('A secure GitHub sign-in needs a registered OAuth App and callback configuration. Do not put a client secret in this app.',
      style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF7F8791))),
    const SizedBox(height: 14),
    TextField(controller: githubClientId, decoration: const InputDecoration(labelText: 'GitHub OAuth App Client ID', border: OutlineInputBorder())),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: () => toast(githubClientId.text.trim().isEmpty ? 'Enter your GitHub OAuth Client ID' : 'OAuth callback and secure token exchange are not configured yet'),
      icon: const Icon(Icons.login), label: const Text('Continue with GitHub')),
    const SizedBox(height: 24),
    const Text('Google sign-in also requires an OAuth/Firebase client configuration.',
      style: TextStyle(height: 1.5, fontSize: 12, color: Color(0xFF7F8791))),
  ]);

  Widget _simpleNavPage(String title, IconData icon, String description) => Center(child: Padding(
    padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 42, color: const Color(0xFF89919B)), const SizedBox(height: 14),
      Text(title, style: const TextStyle(fontSize: 20, color: Color(0xFF303840))),
      const SizedBox(height: 8), Text(description, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF89919B))),
    ])));

  Widget welcome() => Container(
    color: bg,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height * .68),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 18),
          Row(children: [
            Container(width: 54, height: 54,
              decoration: BoxDecoration(color: const Color(0xFF153B5C), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.code_rounded, color: Color(0xFF42A5F5), size: 32)),
            const SizedBox(width: 14),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('VSxxoid', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700, color: Color(0xFFE6E6E6))),
              SizedBox(height: 3),
              Text('Code editor for Android', style: TextStyle(fontSize: 12, color: muted)),
            ])),
          ]),
          const SizedBox(height: 34),
          const Text('START', style: TextStyle(fontSize: 10, letterSpacing: 1.5, color: Color(0xFF9DA3AA), fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          _welcomeAction(Icons.note_add_outlined, 'New File', 'Create a file in your workspace', () async {
            if (root == null) await openProject();
            if (root != null && mounted) await createItem(folder: false);
          }),
          _welcomeAction(Icons.folder_open_outlined, 'Open Folder', 'Open a project from device storage', openProject),
          _welcomeAction(Icons.history_rounded, 'Recent Folders', 'Continue working on a saved project', () async {
            final grants = await saf.persistedPermissions();
            if (grants.isEmpty) { toast('No recent folders. Open a folder first.'); return; }
            final selected = await showModalBottomSheet<SafDocumentFile>(
              context: context, backgroundColor: panel,
              builder: (context) => SafeArea(child: ListView(shrinkWrap: true,
                children: grants.map((grant) => ListTile(
                  leading: const Icon(Icons.folder_outlined, color: blue),
                  title: Text(grant.uri.split('/').last),
                  subtitle: Text(grant.uri, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () async { final dir = await saf.stat(grant.uri); if (dir != null) Navigator.pop(context, dir); },
                )).toList())),
            );
            if (selected != null && mounted) {
              setState(() { root = selected; docs.clear(); active = -1; editor.clear(); treeRevision++; status = 'Project opened'; });
            }
          }),
          const SizedBox(height: 28),
          const Text('PREFERENCES', style: TextStyle(fontSize: 10, letterSpacing: 1.5, color: muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _welcomeAction(Icons.palette_outlined, 'Appearance', 'Switch editor theme', () => darkTheme.value = !darkTheme.value),
          _welcomeAction(Icons.extension_outlined, 'Extensions', 'Manage language packs', extensions),
          _welcomeAction(Icons.settings_outlined, 'Editor Settings', 'Font size, word wrap and editor options', editorSettings),
          const SizedBox(height: 22),
          const Divider(color: edge),
          const SizedBox(height: 10),
          const Text('VSxxoid  •  Mobile code workspace', style: TextStyle(fontSize: 10, color: muted)),
        ]),
      ),
    ),
  );

  Widget _welcomeAction(IconData icon, String title, String subtitle, VoidCallback onTap) =>
    Material(
      color: Colors.transparent,
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, size: 19, color: muted),
        title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 10, color: muted)),
        onTap: onTap,
      ),
    );

  Widget tabBar() => SizedBox(height: 38, child: Container(
    color: const Color(0xFF252526),
    child: ListView(scrollDirection: Axis.horizontal, children: docs.asMap().entries.map((e) =>
      InkWell(onTap: () => selectDoc(e.key), child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: e.key == active ? bg : const Color(0xFF2D2D30),
          border: Border(top: BorderSide(color: e.key == active ? blue : Colors.transparent, width: 2),
            right: const BorderSide(color: edge))),
        child: Row(children: [
          Icon(Icons.insert_drive_file_outlined, size: 13, color: e.key == active ? const Color(0xFF75BEFF) : muted),
          const SizedBox(width: 6),
          Text(e.value.name, style: TextStyle(fontSize: 11, color: e.key == active ? const Color(0xFFE6E6E6) : muted)),
          if (e.value.dirty) const Padding(padding: EdgeInsets.only(left: 5), child: Icon(Icons.circle, size: 6, color: Color(0xFFE2C08D))),
          GestureDetector(onTap: () => closeDoc(e.key), child: const Padding(padding: EdgeInsets.only(left: 8),
            child: Icon(Icons.close, size: 12, color: muted))),
        ]),
      ))).toList())));

  Widget editorPane() => Column(children: [
    Container(height: 38, color: const Color(0xFF252526), child: Row(children: [
      action(Icons.search, 'Find and replace', searchReplace),
      action(Icons.format_line_spacing, 'Go to line', goToLine),
      action(Icons.remove, 'Decrease font size', () => setState(() => editorFontSize = (editorFontSize - 1).clamp(10, 22).toDouble())),
      action(Icons.add, 'Increase font size', () => setState(() => editorFontSize = (editorFontSize + 1).clamp(10, 22).toDouble())),
      const Spacer(),
      action(Icons.code, 'Insert braces', () => insertText('{}')),
      action(Icons.bug_report_outlined, 'Problems', showDiagnostics),
      if (editor.language == 'python') action(Icons.extension_outlined, 'Python snippets', insertPythonSnippet),
      action(Icons.format_quote, 'Insert quotes', () => insertText('""')),
      action(Icons.save_outlined, 'Save file', save),
    ])),

    if (showSuggestions) SizedBox(height: 33, child: Container(color: const Color(0xFF202B3A),
      child: ListView(scrollDirection: Axis.horizontal, children: suggestions.map((s) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: ActionChip(label: Text(s, style: const TextStyle(fontSize: 10)), onPressed: () => applySuggestion(s),
            visualDensity: VisualDensity.compact))).toList()))),
    Expanded(child: Row(children: [
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: editor,
        builder: (context, value, _) {
          final lineCount = '\n'.allMatches(value.text).length + 1;
          final lineHeight = editorFontSize * 1.6;
          return Container(
            width: lineCount >= 1000 ? 42 : 34,
            color: panel.withValues(alpha: .35),
            child: SingleChildScrollView(
              controller: lineNumbersScroll,
              physics: const NeverScrollableScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(lineCount, (index) => SizedBox(
                    height: lineHeight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: Text(
                        '${index + 1}',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          height: lineHeight / 10,
                          color: const Color(0xFF718096),
                        ),
                      ),
                    ),
                  )),
                ),
              ),
            ),
          );
        },
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 10, 7, 6),
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.axis == Axis.vertical && lineNumbersScroll.hasClients) {
                final max = lineNumbersScroll.position.maxScrollExtent;
                lineNumbersScroll.jumpTo(notification.metrics.pixels.clamp(0.0, max));
              }
              return false;
            },
            child: TextField(
              controller: editor,
              onChanged: onEdit,
              expands: true,
              maxLines: null,
              minLines: null,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              cursorColor: blue,
              strutStyle: StrutStyle(
                fontFamily: 'monospace',
                fontSize: editorFontSize,
                height: 1.6,
                forceStrutHeight: true,
              ),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: editorFontSize,
                height: 1.6,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
        ),
      ),
    ])),
  ]);

  Widget terminalPanel() => Container(height: terminalLarge ? 270 : 165,
    decoration: const BoxDecoration(color: Color(0xFF141922), border: Border(top: BorderSide(color: edge))),
    child: Column(children: [
      Row(children: [
        const Padding(padding: EdgeInsets.only(left: 9), child: Text('PROJECT CONSOLE', style: TextStyle(fontSize: 9, color: muted))),
        const Spacer(),
        action(Icons.expand, 'Resize console', () => setState(() => terminalLarge = !terminalLarge)),
        action(Icons.delete_sweep_outlined, 'Clear console', () => setState(() => terminalLines.clear())),
        action(Icons.close, 'Hide console', () => setState(() => terminal = false)),
      ]),
      Expanded(child: ListView(padding: const EdgeInsets.symmetric(horizontal: 9),
        children: terminalLines.map((s) => Padding(padding: const EdgeInsets.symmetric(vertical: 2),
          child: SelectableText(s, style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xFFD1DAE7))))).toList())),
      Padding(padding: const EdgeInsets.fromLTRB(8, 2, 8, 5), child: Row(children: [
        const Text('› ', style: TextStyle(color: blue)),
        Expanded(child: TextField(controller: terminalInput, onSubmitted: (s) { runCommand(s); terminalInput.clear(); },
          style: const TextStyle(fontFamily: 'monospace', fontSize: 10),
          decoration: const InputDecoration(hintText: 'Type help...', border: InputBorder.none, isDense: true))),
        IconButton(onPressed: () { runCommand(terminalInput.text); terminalInput.clear(); },
          icon: const Icon(Icons.arrow_upward, size: 15, color: blue)),
      ])),
    ]));

  Widget statusBar() => Container(height: 25, color: const Color(0xFF007ACC),
    padding: const EdgeInsets.symmetric(horizontal: 8), child: Row(children: [
      const Icon(Icons.code, size: 11, color: Colors.white),
      const SizedBox(width: 5),
      Expanded(child: Text(status, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white))),
      if (current != null) Text(current!.ext.toUpperCase(), style: const TextStyle(fontSize: 9, color: Colors.white)),
      const SizedBox(width: 7),
      const Text('UTF-8', style: TextStyle(fontSize: 9, color: Colors.white)),
    ]));
}

class SafFileTree extends StatefulWidget {
  const SafFileTree({super.key, required this.saf, required this.directory, required this.depth, required this.onOpen, required this.onMenu});
  final Saf saf;
  final SafDocumentFile directory;
  final int depth;
  final Future<void> Function(SafDocumentFile file, String parentUri) onOpen;
  final Future<void> Function(SafDocumentFile file, SafDocumentFile parent) onMenu;

  @override
  State<SafFileTree> createState() => _SafFileTreeState();
}

class _SafFileTreeState extends State<SafFileTree> {
  bool expanded = true;
  late Future<List<SafDocumentFile>> entries;

  @override
  void initState() {
    super.initState();
    entries = _load();
  }

  @override
  void didUpdateWidget(covariant SafFileTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.directory.uri != widget.directory.uri) entries = _load();
  }

  Future<List<SafDocumentFile>> _load() async {
    final items = await widget.saf.list(widget.directory.uri);
    items.sort((a, b) {
      if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  void refresh() => setState(() => entries = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SafDocumentFile>>(
    future: entries,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Padding(
          padding: EdgeInsets.only(left: 12 + widget.depth * 8, top: 8, bottom: 8),
          child: Text('Cannot read folder: ${snapshot.error}', style: const TextStyle(fontSize: 10, color: Colors.redAccent)),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator(minHeight: 2));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: snapshot.data!.map((entity) {
          final folder = entity.isDir;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onLongPress: () => widget.onMenu(entity, widget.directory),
                child: InkWell(
                  onTap: () {
                    if (folder) {
                      setState(() => expanded = !expanded);
                    } else {
                      widget.onOpen(entity, widget.directory.uri);
                    }
                  },
                  child: Padding(
                    padding: EdgeInsets.only(left: 5 + widget.depth * 9, top: 7, bottom: 7, right: 4),
                    child: Row(children: [
                      Icon(folder ? (expanded ? Icons.keyboard_arrow_down : Icons.chevron_right) : Icons.circle,
                        size: folder ? 15 : 5, color: folder ? muted : blue),
                      const SizedBox(width: 5),
                      Icon(folder ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
                        size: 14, color: folder ? const Color(0xFFD7B879) : muted),
                      const SizedBox(width: 6),
                      Expanded(child: Text(entity.name, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Color(0xFFD4DBE5)))),
                    ]),
                  ),
                ),
              ),
              if (folder && expanded && widget.depth < 5)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: SafFileTree(
                    key: ValueKey(entity.uri),
                    saf: widget.saf,
                    directory: entity,
                    depth: widget.depth + 1,
                    onOpen: widget.onOpen,
                    onMenu: widget.onMenu,
                  ),
                ),
            ],
          );
        }).toList(),
      );
    },
  );
}

String mimeFor(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  switch (ext) {
    case 'html': case 'htm': return 'text/html';
    case 'css': return 'text/css';
    case 'js': case 'mjs': return 'text/javascript';
    case 'json': return 'application/json';
    case 'dart': case 'txt': case 'md': case 'py': case 'java': case 'cpp': case 'h': case 'xml': case 'yaml': case 'yml': return 'text/plain';
    case 'png': return 'image/png';
    case 'jpg': case 'jpeg': return 'image/jpeg';
    case 'pdf': return 'application/pdf';
    default: return 'application/octet-stream';
  }
}
).hasMatch(previousLine) ? '    ' : '';
        final insertion = indent + extra;
        if (insertion.isNotEmpty) {
          final updated = value.substring(0, caret) + insertion + value.substring(caret);
          editor.value = TextEditingValue(text: updated, selection: TextSelection.collapsed(offset: caret + insertion.length));
          value = updated;
        }
      }
    }
    current!.text = value;
    current!.dirty = true;
    final pos = editor.selection.baseOffset.clamp(0, value.length).toInt();
    final before = value.substring(0, pos);
    final word = RegExp(r'[A-Za-z_][A-Za-z0-9_]*$').stringMatch(before) ?? '';
    const all = ['class', 'const', 'final', 'function', 'return', 'import', 'async', 'await', 'body', 'button', 'document', 'div', 'html', 'head', 'style', 'script', 'Widget', 'StatefulWidget', 'StatelessWidget', 'print', 'public', 'static', 'void', 'int'];
    suggestions
      ..clear()
      ..addAll(word.length < 2 ? [] : all.where((s) => s.toLowerCase().startsWith(word.toLowerCase()) && s != word).take(5));
    setState(() => showSuggestions = suggestions.isNotEmpty);
  }

  List<String> get diagnostics {
    if (current == null) return [];
    final result = <String>[];
    final source = editor.text;
    final stack = <String>[];
    const pairs = {')':'(', ']':'[', '}':'{'};
    for (var i=0;i<source.length;i++) {
      final c=source[i];
      if ('([{'.contains(c)) stack.add(c);
      if (pairs.containsKey(c)) {
        if (stack.isEmpty || stack.removeLast()!=pairs[c]) result.add('Unexpected $c at character ${i+1}');
      }
    }
    for (final c in stack) { result.add('Unclosed $c bracket'); }
    final lines=source.split('\n');
    for (var i=0;i<lines.length;i++) {
      if (lines[i].trimRight()!=lines[i]) result.add('Trailing whitespace on line ${i+1}');
      if (editor.language=='python' && lines[i].trim().startsWith('print ') && !lines[i].trim().startsWith('print(')) result.add('Python 3: use print(...) on line ${i+1}');
    }
    return result;
  }

  void showDiagnostics() {
    final items=diagnostics;
    showModalBottomSheet(context:context,backgroundColor:panel,
      builder:(ctx)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
        ListTile(title:Text('Problems (${items.length})'),trailing:IconButton(icon:const Icon(Icons.close),onPressed:()=>Navigator.pop(ctx))),
        if(items.isEmpty) const Padding(padding:EdgeInsets.all(24),child:Text('No basic editor issues found')),
        ...items.take(60).map((e)=>ListTile(dense:true,leading:const Icon(Icons.warning_amber,color:Colors.orange),title:Text(e,style:const TextStyle(fontSize:12)))),
      ])));
  }

  Future<void> insertPythonSnippet() async {
    const snippets=<String,String>{
      'Print':'print("Hello, world!")',
      'Main guard':'if __name__ == "__main__":\n    main()',
      'Function':'def function_name():\n    pass',
      'Class':'class MyClass:\n    def __init__(self):\n        pass',
      'For loop':'for item in items:\n    print(item)',
      'Try / except':'try:\n    pass\nexcept Exception as error:\n    print(error)',
      'Read text file':'from pathlib import Path\ntext = Path("file.txt").read_text(encoding="utf-8")',
    };
    final value=await showModalBottomSheet<String>(context:context,backgroundColor:panel,
      builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:snippets.entries.map((e)=>ListTile(
        title:Text(e.key),subtitle:Text(e.value,maxLines:2,overflow:TextOverflow.ellipsis),
        onTap:()=>Navigator.pop(ctx,e.value))).toList())));
    if(value!=null) insertText(value);
  }

  void applySuggestion(String word) {
    final value = editor.text;
    final pos = editor.selection.baseOffset.clamp(0, value.length);
    final before = value.substring(0, pos);
    final typed = RegExp(r'[A-Za-z_][A-Za-z0-9_]*$').stringMatch(before) ?? '';
    final start = pos - typed.length;
    editor.value = TextEditingValue(text: value.replaceRange(start, pos, word),
      selection: TextSelection.collapsed(offset: start + word.length));
    onEdit(editor.text);
  }


  Future<void> searchReplace() async {
    if (current == null) { toast('Open a file first'); return; }
    final find = TextEditingController();
    final replace = TextEditingController();
    await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Find and replace'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: find, autofocus: true, decoration: const InputDecoration(labelText: 'Find')),
        const SizedBox(height: 8),
        TextField(controller: replace, decoration: const InputDecoration(labelText: 'Replace with')),
      ]),
      actions: [
        TextButton(onPressed: () {
          final q = find.text;
          if (q.isEmpty) return;
          final start = editor.selection.baseOffset.clamp(0, editor.text.length);
          var index = editor.text.indexOf(q, start);
          if (index < 0) index = editor.text.indexOf(q);
          if (index < 0) { toast('No match found'); return; }
          editor.selection = TextSelection(baseOffset: index, extentOffset: index + q.length);
          Navigator.pop(dialogContext);
        }, child: const Text('Find next')),
        TextButton(onPressed: () {
          final q = find.text;
          if (q.isEmpty) return;
          final updated = editor.text.replaceAll(q, replace.text);
          editor.value = TextEditingValue(text: updated, selection: TextSelection.collapsed(offset: updated.length));
          onEdit(updated);
          Navigator.pop(dialogContext);
        }, child: const Text('Replace all')),
        FilledButton(onPressed: () {
          final q = find.text;
          final sel = editor.selection;
          if (q.isNotEmpty && sel.start >= 0 && sel.end <= editor.text.length && editor.text.substring(sel.start, sel.end) == q) {
            editor.value = TextEditingValue(text: editor.text.replaceRange(sel.start, sel.end, replace.text),
              selection: TextSelection.collapsed(offset: sel.start + replace.text.length));
            onEdit(editor.text);
          }
          Navigator.pop(dialogContext);
        }, child: const Text('Replace')),
      ],
    ));
    find.dispose();
    replace.dispose();
  }

  Future<void> goToLine() async {
    if (current == null) return;
    final input = TextEditingController();
    final line = await showDialog<int>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Go to line'),
      content: TextField(controller: input, autofocus: true, keyboardType: TextInputType.number,
        decoration: const InputDecoration(hintText: 'Line number'),
        onSubmitted: (_) => Navigator.pop(dialogContext, int.tryParse(input.text))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, int.tryParse(input.text)), child: const Text('Go')),
      ],
    ));
    input.dispose();
    if (line == null || line < 1) return;
    final lines = editor.text.split('\n');
    final target = (line - 1).clamp(0, lines.length - 1);
    final offset = lines.take(target).fold<int>(0, (sum, item) => sum + item.length + 1);
    editor.selection = TextSelection.collapsed(offset: offset.clamp(0, editor.text.length));
    toast('Line ${target + 1} of ${lines.length}');
  }

  Future<void> editorSettings() async {
    await showModalBottomSheet<void>(context: context, backgroundColor: panel, isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheet) => SafeArea(
        child: Padding(padding: const EdgeInsets.all(18), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Editor settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 18),
          Row(children: [const Expanded(child: Text('Font size')), Text('${editorFontSize.toStringAsFixed(0)} px')]),
          Slider(value: editorFontSize, min: 10, max: 22, divisions: 12,
            onChanged: (v) { setSheet(() => editorFontSize = v); setState(() {}); }),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Word wrap'), value: wordWrap,
            onChanged: (v) { setSheet(() => wordWrap = v); setState(() {}); }),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Dark theme'), value: darkTheme.value,
            onChanged: (v) { darkTheme.value = v; setSheet(() {}); }),
          const SizedBox(height: 8),
        ])),
      )),
    );
  }

  void insertText(String value) {
    final selection = editor.selection;
    final start = selection.start.clamp(0, editor.text.length);
    final end = selection.end.clamp(start, editor.text.length);
    final updated = editor.text.replaceRange(start, end, value);
    editor.value = TextEditingValue(text: updated, selection: TextSelection.collapsed(offset: start + value.length));
    onEdit(updated);
  }

  Future<void> runHtml() async {
    if (current == null || !['html', 'htm'].contains(current!.ext)) {
      toast('HTML preview works with .html files. Other languages need their own runtime.');
      return;
    }
    final web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..loadHtmlString(editor.text);
    if (!mounted) return;
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: panel,
      builder: (context) => SizedBox(height: MediaQuery.of(context).size.height * .85,
        child: Column(children: [
          ListTile(title: const Text('HTML Preview'), trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
          Expanded(child: WebViewWidget(controller: web)),
        ])));
  }

  Future<void> itemMenu(SafDocumentFile entity, SafDocumentFile parent) async {
    final action = await showModalBottomSheet<String>(context: context, backgroundColor: panel,
      builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.note_add), title: const Text('New file here'), onTap: () => Navigator.pop(context, 'file')),
        ListTile(leading: const Icon(Icons.create_new_folder), title: const Text('New folder here'), onTap: () => Navigator.pop(context, 'folder')),
        ListTile(leading: const Icon(Icons.drive_file_rename_outline), title: const Text('Rename'), onTap: () => Navigator.pop(context, 'rename')),
        ListTile(leading: const Icon(Icons.delete_outline, color: Colors.redAccent), title: const Text('Delete'), onTap: () => Navigator.pop(context, 'delete')),
      ])));
    if (action == 'file') return createItem(folder: false, parent: entity.isDir ? entity : parent);
    if (action == 'folder') return createItem(folder: true, parent: entity.isDir ? entity : parent);
    if (action == 'rename') return renameItem(entity);
    if (action == 'delete') return deleteItem(entity);
  }

  Future<void> renameItem(SafDocumentFile entity) async {
    final old = entity.name;
    final input = TextEditingController(text: old);
    final name = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      backgroundColor: panel, title: const Text('Rename'), content: TextField(controller: input, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, input.text.trim()), child: const Text('Rename')),
      ]));
    input.dispose();
    if (name == null || name.isEmpty || name.contains('/') || name.contains(r'\')) return;
    try {
      await saf.rename(entity.uri, name);
      setState(() { treeRevision++; status = 'Renamed'; });
    } catch (e) { toast('Rename failed: $e'); }
  }

  Future<void> deleteItem(SafDocumentFile entity) async {
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      backgroundColor: panel, title: const Text('Delete item?'),
      content: Text('Delete ${entity.name}?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
      ]));
    if (yes != true) return;
    try {
      await saf.delete(entity.uri);
      setState(() {
        docs.removeWhere((d) => d.path == entity.uri);
        if (docs.isEmpty) { active = -1; editor.clear(); }
        else if (active >= docs.length) { active = docs.length - 1; editor.text = current!.text; }
        treeRevision++;
        status = 'Deleted';
      });
    } catch (e) { toast('Delete failed: $e'); }
  }

  Future<void> runCommand(String input) async {
    final cmd = input.trim();
    if (cmd.isEmpty) return;
    final parts = cmd.split(RegExp(r'\\s+'));
    final op = parts.first.toLowerCase();
    final arg = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    var out = '';
    try {
      switch (op) {
        case 'help':
          out = 'Commands: pwd, ls, cat <file>, echo <text>, clear, help\\nFile operations use the Android document permission granted for this project.';
          break;
        case 'pwd':
          out = root?.uri ?? 'No project opened';
          break;
        case 'ls':
          out = root == null ? 'No project opened' : (await saf.list(root!.uri)).map((e) => e.name + (e.isDir ? '/' : '')).join('\\n');
          break;
        case 'cat':
          if (root == null || arg.isEmpty || arg.contains('/') || arg.contains(r'\\')) {
            out = 'Usage: cat <file name>';
          } else {
            final file = await saf.child(root!.uri, [arg]);
            out = file == null || file.isDir ? 'File not found' : utf8.decode(await saf.readFileBytes(file.uri), allowMalformed: true);
          }
          break;
        case 'echo':
          out = arg;
          break;
        case 'clear':
          setState(() => terminalLines.clear());
          return;
        default:
          out = 'Unknown command. Type help.';
      }
    } catch (e) { out = 'Error: $e'; }
    if (!mounted) return;
    setState(() { terminalLines.add('> $cmd'); terminalLines.add(out); if (terminalLines.length > 80) terminalLines.removeRange(0, terminalLines.length - 80); });
  }

  Future<void> extensions() async {
    const packs = ['HTML & CSS', 'Dart Basics', 'JavaScript Basics', 'Python Pack', 'C++ Pack', 'Java Pack', 'Minimal Dark Theme'];
    await showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: panel,
      builder: (context) => StatefulBuilder(builder: (context, setSheet) => SizedBox(height: MediaQuery.of(context).size.height * .7,
        child: Column(children: [
          const ListTile(title: Text('Extension Manager'), subtitle: Text('Built-in language and theme packs')),
          const Divider(color: edge),
          Expanded(child: ListView(children: packs.map((p) => SwitchListTile(
            value: installed.contains(p), title: Text(p, style: const TextStyle(fontSize: 13)),
            subtitle: const Text('Enables editor language support and suggestions', style: TextStyle(fontSize: 10, color: muted)),
            onChanged: (v) => setSheet(() { if (v) { installed.add(p); } else { installed.remove(p); } }),
          )).toList())),
          Padding(padding: const EdgeInsets.all(12), child: Text('${installed.length} packs enabled', style: const TextStyle(color: muted))),
        ]))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Column(children: [
      topBar(),
      Expanded(child: Stack(children: [
        Positioned.fill(child: Column(children: [
          if (current != null) tabBar(),
          Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 200), switchInCurve: Curves.easeOut, switchOutCurve: Curves.easeIn, child: current == null ? KeyedSubtree(key: const ValueKey('welcome'), child: welcome()) : KeyedSubtree(key: ValueKey('editor-$active-${current!.name}'), child: editorPane()))),
          if (terminal) terminalPanel(),
        ])),
        if (explorer) ...[
          Positioned.fill(child: GestureDetector(
            onTap: () => setState(() => explorer = false),
            child: Container(color: Colors.black.withValues(alpha: .48)),
          )),
          Positioned(left: 0, top: 0, bottom: 0,
            width: MediaQuery.of(context).size.width * .78,
            child: Material(elevation: 14, color: panel,
              child: navigationPanel())),
        ],
      ])),
      statusBar(),
    ])),
  );

  Widget action(IconData icon, String tip, VoidCallback fn) => IconButton(
    tooltip: tip, onPressed: fn, visualDensity: VisualDensity.compact,
    icon: Icon(icon, size: 18, color: muted));

  Widget topBar() => Container(
    height: 48,
    color: const Color(0xFF202020),
    padding: const EdgeInsets.symmetric(horizontal: 5),
    child: Row(children: [
      action(Icons.menu_rounded, 'Explorer', () => setState(() => explorer = !explorer)),
      Container(width: 1, height: 24, color: edge, margin: const EdgeInsets.symmetric(horizontal: 5)),
      Container(
        width: 27, height: 27,
        decoration: BoxDecoration(color: const Color(0xFF153B5C), borderRadius: BorderRadius.circular(6)),
        child: const Icon(Icons.code_rounded, size: 19, color: Color(0xFF42A5F5)),
      ),
      const SizedBox(width: 8),
      Expanded(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(current?.name ?? 'VSxxoid',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFE6E6E6))),
          Text(root?.name ?? 'Acode-style mobile editor',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9, color: muted)),
        ],
      )),
      action(Icons.search_rounded, 'Find in file', searchReplace),
      action(Icons.save_outlined, 'Save', save),
      PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, color: muted, size: 20),
        color: const Color(0xFF2D2D30),
        onSelected: (value) {
          switch (value) {
            case 'new': createItem(folder: false); break;
            case 'folder': openProject(); break;
            case 'terminal': setState(() => terminal = !terminal); break;
            case 'extensions': extensions(); break;
            case 'theme': darkTheme.value = !darkTheme.value; break;
            case 'run': runHtml(); break;
            case 'settings': editorSettings(); break;
            case 'line': goToLine(); break;
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'new', child: ListTile(leading: Icon(Icons.note_add_outlined), title: Text('New file'))),
          PopupMenuItem(value: 'folder', child: ListTile(leading: Icon(Icons.folder_open), title: Text('Open folder'))),
          PopupMenuItem(value: 'terminal', child: ListTile(leading: Icon(Icons.terminal), title: Text('Terminal'))),
          PopupMenuItem(value: 'run', child: ListTile(leading: Icon(Icons.play_arrow), title: Text('Run / Preview'))),
          PopupMenuItem(value: 'line', child: ListTile(leading: Icon(Icons.format_line_spacing), title: Text('Go to line'))),
          PopupMenuItem(value: 'extensions', child: ListTile(leading: Icon(Icons.extension_outlined), title: Text('Extensions'))),
          PopupMenuItem(value: 'theme', child: ListTile(leading: Icon(Icons.palette_outlined), title: Text('Theme'))),
          PopupMenuItem(value: 'settings', child: ListTile(leading: Icon(Icons.settings_outlined), title: Text('Settings'))),
        ],
      ),
    ]),
  );

  Widget navigationPanel() => Container(
    color: const Color(0xFFF5F6F8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 64, child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _navIcon(Icons.send_outlined, 0, 'Navigation'),
        _navIcon(Icons.folder_outlined, 1, 'Projects'),
        _navIcon(Icons.manage_search, 2, 'Discover'),
        _navIcon(Icons.device_hub_outlined, 3, 'Git'),
        _navIcon(Icons.person_outline, 4, 'Account'),
      ])),
      const Divider(height: 1, color: Color(0xFFDDE1E6)),
      Expanded(child: _navigationContent()),
      Container(height: 54, decoration: const BoxDecoration(
        color: Color(0xFFF5F6F8), border: Border(top: BorderSide(color: Color(0xFFDDE1E6)))),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _bottomNavAction(Icons.search, 'Search', () => searchReplace()),
          _bottomNavAction(Icons.check_box_outlined, 'Select', () => toast('Select files by long-pressing them')),
          _bottomNavAction(Icons.location_on_outlined, 'Location', () => toast('Project location')),
          _bottomNavAction(Icons.swap_vert, 'Sort', () => setState(() => treeRevision++)),
          _bottomNavAction(Icons.note_add_outlined, 'New file', () => createItem(folder: false)),
          _bottomNavAction(Icons.create_new_folder_outlined, 'New folder', () => createItem(folder: true)),
        ])),
    ]),
  );

  Widget _navIcon(IconData icon, int index, String label) => InkWell(
    onTap: () => setState(() => navigationIndex = index),
    child: SizedBox(width: 54, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 25, color: navigationIndex == index ? const Color(0xFF252A31) : const Color(0xFF858C96)),
      const SizedBox(height: 8),
      Container(height: 2, width: 42, color: navigationIndex == index ? const Color(0xFF333941) : Colors.transparent),
    ])),
  );

  Widget _bottomNavAction(IconData icon, String tip, VoidCallback onTap) => IconButton(
    tooltip: tip, onPressed: onTap, icon: Icon(icon, size: 21, color: const Color(0xFF77818D)));

  Widget _navigationContent() {
    if (navigationIndex == 4) return _accountContent();
    if (navigationIndex == 1) return _projectsContent();
    if (navigationIndex == 2) return _simpleNavPage('Discover', Icons.travel_explore, 'Explore tools, themes and community resources');
    if (navigationIndex == 3) return _simpleNavPage('Git', Icons.device_hub_outlined, 'Connect a Git repository to your workspace');
    return _homeNavigationContent();
  }

  Widget _homeNavigationContent() => ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 18), children: [
    Row(children: [const Expanded(child: Text('Navigation', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: Color(0xFF252A31)))),
      IconButton(onPressed: () => showModalBottomSheet(context: context, builder: (_) => const SafeArea(child: ListTile(title: Text('VSxxoid navigation')))), icon: const Icon(Icons.more_horiz, color: Color(0xFF89919B)))]),
    const SizedBox(height: 10),
    Container(padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 8), decoration: BoxDecoration(
      border: Border.all(color: const Color(0xFFDDE1E6)), borderRadius: BorderRadius.circular(12)),
      child: GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 3, mainAxisSpacing: 14, crossAxisSpacing: 8, childAspectRatio: 1.15,
        children: [
          _navTile(Icons.inbox_outlined, 'Projects', () => setState(() => navigationIndex = 1)),
          _navTile(Icons.code, 'Editor', () => setState(() => explorer = false)),
          _navTile(Icons.settings_outlined, 'Settings', editorSettings),
          _navTile(Icons.travel_explore, 'Discover', () => setState(() => navigationIndex = 2)),
          _navTile(Icons.science_outlined, 'My Labs', () => toast('Labs are coming soon')),
          _navTile(Icons.fact_check_outlined, 'Change Log', () => toast('VSxxoid change log')),
        ])),
    const SizedBox(height: 26),
    const Text('Recent', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Color(0xFF252A31))),
    const SizedBox(height: 10),
    if (root != null) _recentProjectTile(root!.name, 'Internal', () => setState(() => navigationIndex = 1)),
    ...['Gyro Controller','Self Drive Car','Memory Match','Hello','132.html','Snake Game','Learning Phase','React'].map((name) =>
      _recentProjectTile(name, 'Recent', () => toast('Open a project folder to browse its files'))),
  ]);

  Widget _navTile(IconData icon, String title, VoidCallback onTap) => InkWell(
    borderRadius: BorderRadius.circular(10), onTap: onTap, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 25, color: const Color(0xFF626D79)), const SizedBox(height: 8),
      Text(title, style: const TextStyle(fontSize: 12, color: Color(0xFF626D79))),
    ]));

  Widget _recentProjectTile(String name, String source, VoidCallback onTap) => InkWell(
    onTap: onTap, child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE2E5E9)))),
      child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: const TextStyle(fontSize: 15, color: Color(0xFF343A40))),
        const SizedBox(height: 5), Text(source, style: const TextStyle(fontSize: 12, color: Color(0xFF8A929C))),
      ])), Text(source == 'Internal' ? 'Internal' : 'External', style: const TextStyle(fontSize: 12, color: Color(0xFF89919B)))])));

  Widget _projectsContent() => ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 18), children: [
    Row(children: [const Expanded(child: Text('Projects', style: TextStyle(fontSize: 20, color: Color(0xFF252A31)))),
      IconButton(onPressed: openProject, icon: const Icon(Icons.create_new_folder_outlined))]),
    if (root == null) ...[
      const SizedBox(height: 90), const Icon(Icons.folder_open_outlined, size: 44, color: Color(0xFF929AA4)),
      const SizedBox(height: 12), const Center(child: Text('No project opened', style: TextStyle(color: Color(0xFF7D8792)))),
      const SizedBox(height: 14), Center(child: FilledButton(onPressed: openProject, child: const Text('Open folder'))),
    ] else ...[
      _recentProjectTile(root!.name, 'Current project', () {}),
      const SizedBox(height: 12),
      FutureBuilder<List<SafDocumentFile>>(future: saf.list(root!.uri), builder: (context, snap) {
        if (!snap.hasData) return const LinearProgressIndicator();
        final files = snap.data!..sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return Column(children: files.map((file) => ListTile(
          dense: true, leading: Icon(file.isDir ? Icons.folder_outlined : _fileIcon(file.name), color: file.isDir ? const Color(0xFFD5A64A) : const Color(0xFF77818D)),
          title: Text(file.name, style: const TextStyle(fontSize: 14, color: Color(0xFF343A40))),
          trailing: const Icon(Icons.more_horiz, color: Color(0xFF89919B)),
          onTap: () => file.isDir ? toast('Folder: ${file.name}') : openFile(file, root!.uri),
          onLongPress: () => itemMenu(file, root!),
        )).toList());
      }),
    ],
  ]);

  IconData _fileIcon(String name) {
    final ext = name.split('.').last.toLowerCase();
    if (['html','htm'].contains(ext)) return Icons.code;
    if (ext == 'py') return Icons.code;
    if (['js','ts'].contains(ext)) return Icons.code;
    if (ext == 'css') return Icons.code;
    return Icons.insert_drive_file_outlined;
  }

  Widget _accountContent() => ListView(padding: const EdgeInsets.fromLTRB(24, 22, 24, 18), children: [
    const Text('Sign In', style: TextStyle(fontSize: 20, color: Color(0xFF252A31))),
    const SizedBox(height: 24),
    const Text('GitHub account connection', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF30343A))),
    const SizedBox(height: 8),
    const Text('A secure GitHub sign-in needs a registered OAuth App and callback configuration. Do not put a client secret in this app.',
      style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF7F8791))),
    const SizedBox(height: 14),
    TextField(controller: githubClientId, decoration: const InputDecoration(labelText: 'GitHub OAuth App Client ID', border: OutlineInputBorder())),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: () => toast(githubClientId.text.trim().isEmpty ? 'Enter your GitHub OAuth Client ID' : 'OAuth callback and secure token exchange are not configured yet'),
      icon: const Icon(Icons.login), label: const Text('Continue with GitHub')),
    const SizedBox(height: 24),
    const Text('Google sign-in also requires an OAuth/Firebase client configuration.',
      style: TextStyle(height: 1.5, fontSize: 12, color: Color(0xFF7F8791))),
  ]);

  Widget _simpleNavPage(String title, IconData icon, String description) => Center(child: Padding(
    padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 42, color: const Color(0xFF89919B)), const SizedBox(height: 14),
      Text(title, style: const TextStyle(fontSize: 20, color: Color(0xFF303840))),
      const SizedBox(height: 8), Text(description, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF89919B))),
    ])));

  Widget welcome() => Container(
    color: bg,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height * .68),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 18),
          Row(children: [
            Container(width: 54, height: 54,
              decoration: BoxDecoration(color: const Color(0xFF153B5C), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.code_rounded, color: Color(0xFF42A5F5), size: 32)),
            const SizedBox(width: 14),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('VSxxoid', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700, color: Color(0xFFE6E6E6))),
              SizedBox(height: 3),
              Text('Code editor for Android', style: TextStyle(fontSize: 12, color: muted)),
            ])),
          ]),
          const SizedBox(height: 34),
          const Text('START', style: TextStyle(fontSize: 10, letterSpacing: 1.5, color: Color(0xFF9DA3AA), fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          _welcomeAction(Icons.note_add_outlined, 'New File', 'Create a file in your workspace', () async {
            if (root == null) await openProject();
            if (root != null && mounted) await createItem(folder: false);
          }),
          _welcomeAction(Icons.folder_open_outlined, 'Open Folder', 'Open a project from device storage', openProject),
          _welcomeAction(Icons.history_rounded, 'Recent Folders', 'Continue working on a saved project', () async {
            final grants = await saf.persistedPermissions();
            if (grants.isEmpty) { toast('No recent folders. Open a folder first.'); return; }
            final selected = await showModalBottomSheet<SafDocumentFile>(
              context: context, backgroundColor: panel,
              builder: (context) => SafeArea(child: ListView(shrinkWrap: true,
                children: grants.map((grant) => ListTile(
                  leading: const Icon(Icons.folder_outlined, color: blue),
                  title: Text(grant.uri.split('/').last),
                  subtitle: Text(grant.uri, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () async { final dir = await saf.stat(grant.uri); if (dir != null) Navigator.pop(context, dir); },
                )).toList())),
            );
            if (selected != null && mounted) {
              setState(() { root = selected; docs.clear(); active = -1; editor.clear(); treeRevision++; status = 'Project opened'; });
            }
          }),
          const SizedBox(height: 28),
          const Text('PREFERENCES', style: TextStyle(fontSize: 10, letterSpacing: 1.5, color: muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _welcomeAction(Icons.palette_outlined, 'Appearance', 'Switch editor theme', () => darkTheme.value = !darkTheme.value),
          _welcomeAction(Icons.extension_outlined, 'Extensions', 'Manage language packs', extensions),
          _welcomeAction(Icons.settings_outlined, 'Editor Settings', 'Font size, word wrap and editor options', editorSettings),
          const SizedBox(height: 22),
          const Divider(color: edge),
          const SizedBox(height: 10),
          const Text('VSxxoid  •  Mobile code workspace', style: TextStyle(fontSize: 10, color: muted)),
        ]),
      ),
    ),
  );

  Widget _welcomeAction(IconData icon, String title, String subtitle, VoidCallback onTap) =>
    Material(
      color: Colors.transparent,
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, size: 19, color: muted),
        title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 10, color: muted)),
        onTap: onTap,
      ),
    );

  Widget tabBar() => SizedBox(height: 38, child: Container(
    color: const Color(0xFF252526),
    child: ListView(scrollDirection: Axis.horizontal, children: docs.asMap().entries.map((e) =>
      InkWell(onTap: () => selectDoc(e.key), child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: e.key == active ? bg : const Color(0xFF2D2D30),
          border: Border(top: BorderSide(color: e.key == active ? blue : Colors.transparent, width: 2),
            right: const BorderSide(color: edge))),
        child: Row(children: [
          Icon(Icons.insert_drive_file_outlined, size: 13, color: e.key == active ? const Color(0xFF75BEFF) : muted),
          const SizedBox(width: 6),
          Text(e.value.name, style: TextStyle(fontSize: 11, color: e.key == active ? const Color(0xFFE6E6E6) : muted)),
          if (e.value.dirty) const Padding(padding: EdgeInsets.only(left: 5), child: Icon(Icons.circle, size: 6, color: Color(0xFFE2C08D))),
          GestureDetector(onTap: () => closeDoc(e.key), child: const Padding(padding: EdgeInsets.only(left: 8),
            child: Icon(Icons.close, size: 12, color: muted))),
        ]),
      ))).toList())));

  Widget editorPane() => Column(children: [
    Container(height: 38, color: const Color(0xFF252526), child: Row(children: [
      action(Icons.search, 'Find and replace', searchReplace),
      action(Icons.format_line_spacing, 'Go to line', goToLine),
      action(Icons.remove, 'Decrease font size', () => setState(() => editorFontSize = (editorFontSize - 1).clamp(10, 22).toDouble())),
      action(Icons.add, 'Increase font size', () => setState(() => editorFontSize = (editorFontSize + 1).clamp(10, 22).toDouble())),
      const Spacer(),
      action(Icons.code, 'Insert braces', () => insertText('{}')),
      action(Icons.bug_report_outlined, 'Problems', showDiagnostics),
      if (editor.language == 'python') action(Icons.extension_outlined, 'Python snippets', insertPythonSnippet),
      action(Icons.format_quote, 'Insert quotes', () => insertText('""')),
      action(Icons.save_outlined, 'Save file', save),
    ])),

    if (showSuggestions) SizedBox(height: 33, child: Container(color: const Color(0xFF202B3A),
      child: ListView(scrollDirection: Axis.horizontal, children: suggestions.map((s) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: ActionChip(label: Text(s, style: const TextStyle(fontSize: 10)), onPressed: () => applySuggestion(s),
            visualDensity: VisualDensity.compact))).toList()))),
    Expanded(child: Row(children: [
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: editor,
        builder: (context, value, _) {
          final lineCount = '\n'.allMatches(value.text).length + 1;
          final lineHeight = editorFontSize * 1.6;
          return Container(
            width: lineCount >= 1000 ? 42 : 34,
            color: panel.withValues(alpha: .35),
            child: SingleChildScrollView(
              controller: lineNumbersScroll,
              physics: const NeverScrollableScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(lineCount, (index) => SizedBox(
                    height: lineHeight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: Text(
                        '${index + 1}',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          height: lineHeight / 10,
                          color: const Color(0xFF718096),
                        ),
                      ),
                    ),
                  )),
                ),
              ),
            ),
          );
        },
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 10, 7, 6),
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.axis == Axis.vertical && lineNumbersScroll.hasClients) {
                final max = lineNumbersScroll.position.maxScrollExtent;
                lineNumbersScroll.jumpTo(notification.metrics.pixels.clamp(0.0, max));
              }
              return false;
            },
            child: TextField(
              controller: editor,
              onChanged: onEdit,
              expands: true,
              maxLines: null,
              minLines: null,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              cursorColor: blue,
              strutStyle: StrutStyle(
                fontFamily: 'monospace',
                fontSize: editorFontSize,
                height: 1.6,
                forceStrutHeight: true,
              ),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: editorFontSize,
                height: 1.6,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
        ),
      ),
    ])),
  ]);

  Widget terminalPanel() => Container(height: terminalLarge ? 270 : 165,
    decoration: const BoxDecoration(color: Color(0xFF141922), border: Border(top: BorderSide(color: edge))),
    child: Column(children: [
      Row(children: [
        const Padding(padding: EdgeInsets.only(left: 9), child: Text('PROJECT CONSOLE', style: TextStyle(fontSize: 9, color: muted))),
        const Spacer(),
        action(Icons.expand, 'Resize console', () => setState(() => terminalLarge = !terminalLarge)),
        action(Icons.delete_sweep_outlined, 'Clear console', () => setState(() => terminalLines.clear())),
        action(Icons.close, 'Hide console', () => setState(() => terminal = false)),
      ]),
      Expanded(child: ListView(padding: const EdgeInsets.symmetric(horizontal: 9),
        children: terminalLines.map((s) => Padding(padding: const EdgeInsets.symmetric(vertical: 2),
          child: SelectableText(s, style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xFFD1DAE7))))).toList())),
      Padding(padding: const EdgeInsets.fromLTRB(8, 2, 8, 5), child: Row(children: [
        const Text('› ', style: TextStyle(color: blue)),
        Expanded(child: TextField(controller: terminalInput, onSubmitted: (s) { runCommand(s); terminalInput.clear(); },
          style: const TextStyle(fontFamily: 'monospace', fontSize: 10),
          decoration: const InputDecoration(hintText: 'Type help...', border: InputBorder.none, isDense: true))),
        IconButton(onPressed: () { runCommand(terminalInput.text); terminalInput.clear(); },
          icon: const Icon(Icons.arrow_upward, size: 15, color: blue)),
      ])),
    ]));

  Widget statusBar() => Container(height: 25, color: const Color(0xFF007ACC),
    padding: const EdgeInsets.symmetric(horizontal: 8), child: Row(children: [
      const Icon(Icons.code, size: 11, color: Colors.white),
      const SizedBox(width: 5),
      Expanded(child: Text(status, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white))),
      if (current != null) Text(current!.ext.toUpperCase(), style: const TextStyle(fontSize: 9, color: Colors.white)),
      const SizedBox(width: 7),
      const Text('UTF-8', style: TextStyle(fontSize: 9, color: Colors.white)),
    ]));
}

class SafFileTree extends StatefulWidget {
  const SafFileTree({super.key, required this.saf, required this.directory, required this.depth, required this.onOpen, required this.onMenu});
  final Saf saf;
  final SafDocumentFile directory;
  final int depth;
  final Future<void> Function(SafDocumentFile file, String parentUri) onOpen;
  final Future<void> Function(SafDocumentFile file, SafDocumentFile parent) onMenu;

  @override
  State<SafFileTree> createState() => _SafFileTreeState();
}

class _SafFileTreeState extends State<SafFileTree> {
  bool expanded = true;
  late Future<List<SafDocumentFile>> entries;

  @override
  void initState() {
    super.initState();
    entries = _load();
  }

  @override
  void didUpdateWidget(covariant SafFileTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.directory.uri != widget.directory.uri) entries = _load();
  }

  Future<List<SafDocumentFile>> _load() async {
    final items = await widget.saf.list(widget.directory.uri);
    items.sort((a, b) {
      if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  void refresh() => setState(() => entries = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SafDocumentFile>>(
    future: entries,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Padding(
          padding: EdgeInsets.only(left: 12 + widget.depth * 8, top: 8, bottom: 8),
          child: Text('Cannot read folder: ${snapshot.error}', style: const TextStyle(fontSize: 10, color: Colors.redAccent)),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator(minHeight: 2));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: snapshot.data!.map((entity) {
          final folder = entity.isDir;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onLongPress: () => widget.onMenu(entity, widget.directory),
                child: InkWell(
                  onTap: () {
                    if (folder) {
                      setState(() => expanded = !expanded);
                    } else {
                      widget.onOpen(entity, widget.directory.uri);
                    }
                  },
                  child: Padding(
                    padding: EdgeInsets.only(left: 5 + widget.depth * 9, top: 7, bottom: 7, right: 4),
                    child: Row(children: [
                      Icon(folder ? (expanded ? Icons.keyboard_arrow_down : Icons.chevron_right) : Icons.circle,
                        size: folder ? 15 : 5, color: folder ? muted : blue),
                      const SizedBox(width: 5),
                      Icon(folder ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
                        size: 14, color: folder ? const Color(0xFFD7B879) : muted),
                      const SizedBox(width: 6),
                      Expanded(child: Text(entity.name, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Color(0xFFD4DBE5)))),
                    ]),
                  ),
                ),
              ),
              if (folder && expanded && widget.depth < 5)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: SafFileTree(
                    key: ValueKey(entity.uri),
                    saf: widget.saf,
                    directory: entity,
                    depth: widget.depth + 1,
                    onOpen: widget.onOpen,
                    onMenu: widget.onMenu,
                  ),
                ),
            ],
          );
        }).toList(),
      );
    },
  );
}

String mimeFor(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  switch (ext) {
    case 'html': case 'htm': return 'text/html';
    case 'css': return 'text/css';
    case 'js': case 'mjs': return 'text/javascript';
    case 'json': return 'application/json';
    case 'dart': case 'txt': case 'md': case 'py': case 'java': case 'cpp': case 'h': case 'xml': case 'yaml': case 'yml': return 'text/plain';
    case 'png': return 'image/png';
    case 'jpg': case 'jpeg': return 'image/jpeg';
    case 'pdf': return 'application/pdf';
    default: return 'application/octet-stream';
  }
}
