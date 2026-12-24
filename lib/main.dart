import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'export.dart';
import 'setup.dart';

const lessons = {'علوم': Icons.science, 'ریاضی': Icons.calculate, 'مطالعات': Icons.public, 'فارسی': Icons.menu_book, 'عربی': Icons.translate, 'انگلیسی': Icons.abc};
const colors = [Colors.teal, Colors.indigo, Colors.orange, Colors.pink, Colors.brown, Colors.blue];
late List<Map> bank;
late SharedPreferences prefs;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  bank = (jsonDecode(await rootBundle.loadString('assets/questions.json')) as List).cast<Map>();
  ThemeData theme(Brightness b) => ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo, brightness: b));
  runApp(MaterialApp(
    title: 'آزمون بساز',
    debugShowCheckedModeBanner: false,
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    home: const Home(),
  ));
}

void go(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void say(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));

class Tap extends StatefulWidget {
  const Tap({super.key, required this.color, required this.onTap, required this.child});
  final Color color;
  final VoidCallback onTap;
  final Widget child;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: down ? .93 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [widget.color, Color.lerp(widget.color, Colors.black, .3)!]),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: widget.color.withOpacity(.4), blurRadius: 12, offset: const Offset(0, 6))],
            ),
            padding: const EdgeInsets.all(14),
            child: Center(heightFactor: 1, child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold), child: widget.child)),
          ),
        ),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  var grade = 'هفتم';
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('آزمون بساز'), centerTitle: true),
        body: Column(children: [
          SegmentedButton<String>(
            segments: [for (final g in ['هفتم', 'هشتم', 'نهم']) ButtonSegment(value: g, label: Text(g))],
            selected: {grade},
            onSelectionChanged: (s) => setState(() => grade = s.first),
          ),
          Expanded(
            child: GridView.count(crossAxisCount: 2, padding: const EdgeInsets.all(16), mainAxisSpacing: 16, crossAxisSpacing: 16, children: [
              for (final (i, e) in lessons.entries.indexed)
                Tap(
                  color: colors[i],
                  onTap: () {
                    final qs = bank.where((q) => q['grade'] == grade && q['lesson'] == e.key).toList();
                    qs.isEmpty ? say(context, 'سؤال‌های این کتاب به‌زودی اضافه می‌شود') : go(context, Setup(qs));
                  },
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(e.value, size: 54, color: Colors.white), const SizedBox(height: 8), Text(e.key)]),
                ),
            ]),
          ),
        ]),
      );
}

class Preview extends StatefulWidget {
  const Preview(this.picked, this.pool, this.head, this.score, this.kind, {super.key});
  final List<Map> picked, pool;
  final Map<String, String> head;
  final List<double> score;
  final int kind;
  @override
  State<Preview> createState() => _PreviewState();
}

class _PreviewState extends State<Preview> {
  var key = false;

  void swap(int i) {
    final old = widget.picked[i];
    final other = widget.pool.where((q) => q['type'] == old['type'] && q['level'] == old['level'] && q['chapter'] == old['chapter'] && !widget.picked.any((x) => x['q'] == q['q'])).toList()..shuffle();
    if (other.isEmpty) return say(context, 'جایگزین هم‌سطح دیگری نیست');
    setState(() => widget.picked[i] = other.first);
  }

  Future<void> export(bool word) async {
    final save = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.save_alt), title: const Text('ذخیره در گوشی'), onTap: () => Navigator.pop(c, true)),
          ListTile(leading: const Icon(Icons.share), title: const Text('اشتراک‌گذاری'), onTap: () => Navigator.pop(c, false)),
        ]),
      ),
    );
    if (save == null || !mounted) return;
    say(context, 'در حال ساخت فایل…');
    try {
      final rows = layout(widget.kind, widget.head, widget.picked, widget.score, key);
      final bytes = word ? toDocx(rows) : await toPdf(rows);
      final name = 'azmoon-${DateTime.now().millisecondsSinceEpoch}.${word ? 'docx' : 'pdf'}';
      if (save) {
        final path = await FlutterFileDialog.saveFile(params: SaveFileDialogParams(data: bytes, fileName: name));
        if (path != null && mounted) say(context, 'فایل ذخیره شد');
      } else {
        final mime = word ? 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' : 'application/pdf';
        await Share.shareXFiles([XFile.fromData(bytes, mimeType: mime)], fileNameOverrides: [name]);
      }
    } catch (e) {
      if (mounted) say(context, 'خطا در ساخت فایل: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('پیش‌نمایش (${widget.picked.length} سؤال)')),
        body: ListView(children: [
          SwitchListTile(title: const Text('خروجی پاسخ‌نامه'), value: key, onChanged: (v) => setState(() => key = v)),
          for (final (i, q) in widget.picked.indexed)
            Card(
              child: ListTile(
                title: Text(q['q']),
                subtitle: Text('${q['type']} • ${q['level']}\nپاسخ: ${q['answer']}'),
                trailing: IconButton(icon: const Icon(Icons.autorenew), tooltip: 'تعویض سؤال', onPressed: () => swap(i)),
              ),
            ),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: Tap(color: Colors.blue, onTap: () => export(true), child: const Text('Word'))),
              const SizedBox(width: 12),
              Expanded(child: Tap(color: Colors.red, onTap: () => export(false), child: const Text('PDF'))),
            ]),
          ),
        ),
      );
}
