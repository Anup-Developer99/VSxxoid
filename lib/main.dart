import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const VSxxoidApp());

const bg = Color(0xFF101216);
const panel = Color(0xFF191D24);
const line = Color(0xFF2A303B);
const accent = Color(0xFF8DB7FF);
const muted = Color(0xFF8993A3);

class VSxxoidApp extends StatelessWidget {
  const VSxxoidApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'VSxxoid',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: accent, surface: panel),
      useMaterial3: true,
    ),
    home: const Workspace(),
  );
}

class Document {
  Document(this.name, this.content, {this.path, this.dirty = false});
  final String name;
  final String? path;
  String content;
  bool dirty;
  String get type {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? 'TEXT' : name.substring(dot + 1).toUpperCase();
  }
}

class Workspace extends StatefulWidget {
  const Workspace({super.key});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  final docs = <Document>[];
  final editor = TextEditingController();
  final search = TextEditingController();
  final focus = FocusNode();
  int active = -1;
  int untitled = 1;
  bool searching = false;
  String status = 'Ready';
  Document? get current => active < 0 || active >= docs.length ? null : docs[active];

  @override
  void dispose() {
    editor.dispose();
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  void openDocument(Document doc) {
    final old = docs.indexWhere((d) => d.path != null && d.path == doc.path);
    setState(() {
      if (old >= 0) { active = old; } else { docs.add(doc); active = docs.length - 1; }
      editor.text = current!.content;
      status = 'Opened ' + current!.name;
    });
  }

  void newDocument() {
    openDocument(Document('untitled-' + (untitled++).toString() + '.txt', '',
      dirty: true));
    focus.requestFocus();
  }

  Future<void> openFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any, withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      if (file.bytes == null) { setState(() => status = 'Unable to read file'); return; }
      openDocument(Document(file.name,
        utf8.decode(file.bytes!, allowMalformed: true), path: file.path));
    } on PlatformException catch (e) {
      setState(() => status = 'Open failed: ' + (e.message ?? e.code));
    } catch (e) { setState(() => status = 'Open failed: ' + e.toString()); }
  }

  Future<void> exportFile() async {
    if (current == null) { setState(() => status = 'Open or create a file first'); return; }
    try {
      final bytes = Uint8List.fromList(utf8.encode(editor.text));
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Export document', fileName: current!.name,
        type: FileType.any, bytes: bytes,
      );
      if (path == null) { setState(() => status = 'Export cancelled'); return; }
      setState(() {
        current!.content = editor.text;
        current!.dirty = false;
        status = 'Exported ' + current!.name;
      });
    } on PlatformException catch (e) {
      setState(() => status = 'Save failed: ' + (e.message ?? e.code));
    } catch (e) { setState(() => status = 'Save failed: ' + e.toString()); }
  }

  void selectTab(int index) {
    setState(() { active = index; editor.text = docs[index].content; status = docs[index].name; });
  }

  void closeTab(int index) {
    setState(() {
      docs.removeAt(index);
      if (docs.isEmpty) { active = -1; editor.clear(); }
      else {
        if (active > index) active--;
        if (active >= docs.length) active = docs.length - 1;
        editor.text = docs[active].content;
      }
    });
  }

  void edit(String value) {
    if (current == null) return;
    current!.content = value;
    current!.dirty = true;
    setState(() {});
  }

  void findNext() {
    final q = search.text;
    if (q.isEmpty) return;
    final source = editor.text;
    final start = editor.selection.isValid ? editor.selection.end.clamp(0, source.length).toInt() : 0;
    var at = source.indexOf(q, start);
    if (at < 0) at = source.indexOf(q);
    if (at < 0) { setState(() => status = 'No match found'); return; }
    editor.selection = TextSelection(baseOffset: at, extentOffset: at + q.length);
    focus.requestFocus();
    setState(() => status = 'Match at character ' + (at + 1).toString());
  }

  int get lineCount => editor.text.isEmpty ? 1 : '\n'.allMatches(editor.text).length + 1;

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: explorer(),
    body: SafeArea(child: Column(children: [
      topBar(),
      workspaceBar(),
      if (searching) searchBar(),
      Expanded(child: current == null ? welcome() : editorView()),
      statusBar(),
    ])),
  );

  Widget topBar() => Container(
    height: 58, padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: const BoxDecoration(color: panel,
      border: Border(bottom: BorderSide(color: line))),
    child: Row(children: [
      Builder(builder: (context) => IconButton(
        tooltip: 'Explorer', onPressed: () => Scaffold.of(context).openDrawer(),
        icon: const Icon(Icons.menu_rounded, color: muted))),
      const SizedBox(width: 4),
      const Text('VS', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800,
        letterSpacing: -1.5, color: Colors.white)),
      const Text('xxoid', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800,
        letterSpacing: -1.2, color: accent)),
      const Spacer(),
      iconAction(Icons.search_rounded, 'Find', () {
        setState(() => searching = !searching); search.clear();
      }),
      iconAction(Icons.add_rounded, 'New file', newDocument),
      iconAction(Icons.save_outlined, 'Export', exportFile),
    ]),
  );

  Widget iconAction(IconData icon, String tip, VoidCallback action) => IconButton(
    tooltip: tip, onPressed: action, visualDensity: VisualDensity.compact,
    icon: Icon(icon, color: muted, size: 21));

  Widget workspaceBar() => Container(
    height: 39, padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: line))),
    child: Row(children: [
      const Icon(Icons.folder_open_outlined, size: 15, color: muted),
      const SizedBox(width: 9),
      const Text('WORKSPACE', style: TextStyle(color: muted, fontSize: 10,
        fontWeight: FontWeight.w700, letterSpacing: 1.5)),
      const Spacer(),
      Text(docs.length.toString() + ' OPEN',
        style: const TextStyle(color: Color(0xFF657080), fontSize: 9)),
    ]),
  );

  Widget searchBar() => Container(
    color: panel, padding: const EdgeInsets.fromLTRB(12, 5, 8, 5),
    child: Row(children: [
      const Icon(Icons.manage_search, color: muted, size: 19),
      const SizedBox(width: 8),
      Expanded(child: TextField(controller: search, onSubmitted: (_) => findNext(),
        style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
        decoration: const InputDecoration(hintText: 'Find in current file',
          isDense: true, border: InputBorder.none))),
      IconButton(onPressed: findNext,
        icon: const Icon(Icons.arrow_downward, size: 18, color: accent)),
      IconButton(onPressed: () => setState(() => searching = false),
        icon: const Icon(Icons.close, size: 18, color: muted)),
    ]),
  );

  Widget welcome() => Center(child: SingleChildScrollView(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(color: const Color(0xFF202630),
          borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
        child: const Icon(Icons.terminal_rounded, size: 34, color: accent)),
      const SizedBox(height: 25),
      const Text('A quieter place to build.', textAlign: TextAlign.center,
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.7)),
      const SizedBox(height: 9),
      const Text('Open a source file or start with a blank document.',
        textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: muted, height: 1.5)),
      const SizedBox(height: 27),
      welcomeButton(Icons.folder_open_outlined, 'Open a file', openFile, true),
      const SizedBox(height: 10),
      welcomeButton(Icons.note_add_outlined, 'Create new file', newDocument),
      const SizedBox(height: 38),
      const Text('VSXXOID  /  ANDROID EDITION',
        style: TextStyle(color: Color(0xFF586170), fontSize: 9, letterSpacing: 2)),
    ]),
  ));

  Widget welcomeButton(IconData icon, String label, VoidCallback action, [bool primary = false]) =>
    SizedBox(width: 220, height: 46, child: OutlinedButton.icon(
      onPressed: action, icon: Icon(icon, size: 17), label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: primary ? accent : const Color(0xFFCFD5DF),
        backgroundColor: primary ? const Color(0xFF1B293D) : panel,
        side: BorderSide(color: primary ? const Color(0xFF344C6D) : line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ));

  Widget editorView() {
    final doc = current!;
    return Column(children: [
      Container(height: 43, color: panel,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          scrollDirection: Axis.horizontal, itemCount: docs.length,
          separatorBuilder: (_, __) => const VerticalDivider(width: 1, color: line),
          itemBuilder: (context, i) {
            final item = docs[i];
            final selected = i == active;
            return InkWell(onTap: () => selectTab(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(color: selected ? bg : Colors.transparent,
                  border: Border(top: BorderSide(
                    color: selected ? accent : Colors.transparent, width: 2))),
                child: Row(children: [
                  Icon(fileIcon(item.name), size: 14, color: selected ? accent : muted),
                  const SizedBox(width: 7),
                  Text(item.name, style: TextStyle(fontSize: 11,
                    color: selected ? const Color(0xFFE0E5ED) : muted)),
                  if (item.dirty) const Padding(padding: EdgeInsets.only(left: 5),
                    child: Icon(Icons.circle, size: 6, color: accent)),
                  const SizedBox(width: 7),
                  GestureDetector(onTap: () => closeTab(i),
                    child: const Icon(Icons.close, size: 13, color: muted)),
                ]),
              ),
            );
          },
        ),
      ),
      Expanded(child: Container(color: bg,
        padding: const EdgeInsets.only(top: 13, right: 12, bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 42,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(lineCount, (i) {
                return SizedBox(
                  height: 21,
                  child: Text(
                    (i + 1).toString(),
                    style: const TextStyle(
                      color: Color(0xFF566070),
                      fontSize: 11,
                      height: 1.9,
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: TextField(
            key: ValueKey(doc.name + active.toString()),
            controller: editor, focusNode: focus, onChanged: edit,
            expands: true, maxLines: null, minLines: null,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            autocorrect: false, enableSuggestions: false,
            style: const TextStyle(color: Color(0xFFD7DDE7), fontSize: 13,
              height: 1.62, fontFamily: 'monospace'),
            cursorColor: accent,
            decoration: const InputDecoration(border: InputBorder.none,
              isCollapsed: true, contentPadding: EdgeInsets.zero),
          )),
        ]),
      )),
    ]);
  }

  IconData fileIcon(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.dart')) return Icons.flutter_dash;
    if (n.endsWith('.py') || n.endsWith('.json')) return Icons.data_object;
    if (n.endsWith('.html') || n.endsWith('.css')) return Icons.language;
    return Icons.description_outlined;
  }

  Widget explorer() => Drawer(backgroundColor: panel,
    child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(padding: EdgeInsets.fromLTRB(20, 22, 20, 18),
        child: Text('EXPLORER', style: TextStyle(color: muted, fontSize: 11,
          fontWeight: FontWeight.w700, letterSpacing: 1.7))),
      const Divider(color: line, height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(18, 18, 12, 8),
        child: Row(children: [
          const Expanded(child: Text('OPEN EDITORS',
            style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.2))),
          IconButton(tooltip: 'Open file', onPressed: () {
            Navigator.pop(context); openFile();
          }, icon: const Icon(Icons.note_add_outlined, size: 18)),
        ])),
      Expanded(child: docs.isEmpty
        ? const Center(child: Text('No open files', style: TextStyle(color: muted, fontSize: 12)))
        : ListView.builder(itemCount: docs.length, itemBuilder: (context, i) {
            final d = docs[i];
            return ListTile(dense: true, selected: i == active,
              selectedTileColor: const Color(0xFF222C3A),
              leading: Icon(fileIcon(d.name), size: 17, color: accent),
              title: Text(d.name, style: const TextStyle(fontSize: 12),
                overflow: TextOverflow.ellipsis),
              trailing: d.dirty ? const Icon(Icons.circle, size: 6, color: accent) : null,
              onTap: () {
                selectTab(i);
                Navigator.pop(context);
              },
            );
          })),
      const Divider(color: line, height: 1),
      const Padding(padding: EdgeInsets.all(18),
        child: Text('VSxxoid · Android\nA small workspace, built for focus.',
          style: TextStyle(color: Color(0xFF687282), fontSize: 10, height: 1.8))),
    ])));

  Widget statusBar() => Container(height: 27,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0xFF26364B),
    child: Row(children: [
      const Icon(Icons.code_rounded, size: 13, color: Colors.white),
      const SizedBox(width: 7),
      Expanded(child: Text(status, overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFFDCE7F6), fontSize: 10))),
      if (current != null) ...[
        Text(current!.type, style: const TextStyle(
          color: Color(0xFFDCE7F6), fontSize: 9, letterSpacing: 0.7)),
        const SizedBox(width: 12),
      ],
      const Icon(Icons.circle, size: 6, color: Color(0xFF9BC9A5)),
      const SizedBox(width: 5),
      const Text('LOCAL', style: TextStyle(
        color: Color(0xFFDCE7F6), fontSize: 9, letterSpacing: 0.8)),
    ]),
  );
}
