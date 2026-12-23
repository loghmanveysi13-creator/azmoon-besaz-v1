import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'export.dart';

const lessons = {'علوم': Icons.science, 'ریاضی': Icons.calculate, 'مطالعات': Icons.public, 'فارسی': Icons.menu_book, 'عربی': Icons.translate, 'انگلیسی': Icons.abc};
const colors = [Colors.teal, Colors.indigo, Colors.orange, Colors.pink, Colors.brown, Colors.blue];
const types = ['چهارگزینه‌ای', 'صحیح و غلط', 'جای خالی', 'تشریحی'];
const levels = ['آسان', 'متوسط', 'سخت'];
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
            alignment: Alignment.center,
            child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold), child: widget.child),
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

class Setup extends StatefulWidget {
  const Setup(this.qs, {super.key});
  final List<Map> qs;
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  late final chapters = widget.qs.map((q) => q['chapter'] as String).toSet();
  late final chosen = {...chapters};
  final count = {types[0]: 4, types[1]: 4, types[2]: 4, types[3]: 4};
  final score = {types[0]: 1.0, types[1]: .5, types[2]: .75, types[3]: 2.75};
  final level = {for (final l in levels) l: 0};
  final head = {for (final k in ['استان', 'شهرستان', 'آموزشگاه', 'دبیر', 'نوبت', 'تاریخ', 'مدت']) k: prefs.getString(k) ?? ''};
  var kind = 0;

  Widget stepper(String label, int v, void Function(int) set) => Row(children: [
        Expanded(child: Text(label)),
        IconButton.filledTonal(onPressed: v > 0 ? () => setState(() => set(v - 1)) : null, icon: const Icon(Icons.remove)),
        SizedBox(width: 36, child: Text('$v', textAlign: TextAlign.center)),
        IconButton.filledTonal(onPressed: () => setState(() => set(v + 1)), icon: const Icon(Icons.add)),
      ]);

  Widget card(String title, List<Widget> children) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(title, style: Theme.of(context).textTheme.titleMedium), ...children])));

  void make() {
    final pool = widget.qs.where((q) => chosen.contains(q['chapter'])).toList()..shuffle();
    final quota = {...level};
    final picked = <Map>[];
    for (final t in types) {
      final list = pool.where((q) => q['type'] == t).toList();
      for (var i = 0; i < count[t]! && list.isNotEmpty; i++) {
        var j = list.indexWhere((q) => quota[q['level']]! > 0);
        if (j < 0) j = 0;
        final q = list.removeAt(j);
        quota[q['level'] as String] = quota[q['level']]! - 1;
        picked.add(q);
      }
    }
    if (picked.isEmpty) return say(context, 'فصل و تعداد سؤال را انتخاب کنید');
    if (picked.length < count.values.fold(0, (a, b) => a + b)) say(context, 'برای بعضی نوع‌ها سؤال کافی نبود');
    if (quota.values.any((x) => x > 0)) say(context, 'تعداد سطح‌های خواسته‌شده کامل تأمین نشد');
    head.forEach(prefs.setString);
    final h = {...head, 'درس': '${widget.qs.first['lesson']}', 'پایه': '${widget.qs.first['grade']}'};
    go(context, Preview(picked, pool, h, {...score}, kind));
  }

  @override
  Widget build(BuildContext context) {
    final total = types.fold(0.0, (s, t) => s + count[t]! * score[t]!);
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیم آزمون')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          card('فصل‌ها', [
            for (final c in chapters) CheckboxListTile(title: Text(c), value: chosen.contains(c), onChanged: (v) => setState(() => v! ? chosen.add(c) : chosen.remove(c))),
          ]),
          card('تعداد سؤال و بارم هر سؤال', [
            for (final t in types) ...[
              stepper(t, count[t]!, (v) => count[t] = v),
              Slider(value: score[t]!, min: .25, max: 4, divisions: 15, label: '${score[t]}', onChanged: (v) => setState(() => score[t] = v)),
              Text('بارم هر سؤال: ${score[t]}'),
            ],
          ]),
          card('سطح (صفر یعنی فرقی ندارد)', [for (final l in levels) stepper(l, level[l]!, (v) => level[l] = v)]),
          card('سربرگ', [
            SegmentedButton<int>(
              segments: const [ButtonSegment(value: 0, label: Text('مهردار')), ButtonSegment(value: 1, label: Text('وزارتی')), ButtonSegment(value: 2, label: Text('مستمر'))],
              selected: {kind},
              onSelectionChanged: (s) => setState(() => kind = s.first),
            ),
            for (final k in head.keys) TextFormField(initialValue: head[k], onChanged: (v) => head[k] = v, decoration: InputDecoration(labelText: k)),
          ]),
        ]),
      ),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: Tap(color: Colors.indigo, onTap: make, child: Text('ساخت آزمون • جمع بارم $total')))),
    );
  }
}

class Preview extends StatefulWidget {
  const Preview(this.picked, this.pool, this.head, this.score, this.kind, {super.key});
  final List<Map> picked, pool;
  final Map<String, String> head;
  final Map<String, double> score;
  final int kind;
  @override
  State<Preview> createState() => _PreviewState();
}

class _PreviewState extends State<Preview> {
  var key = false;

  void swap(int i) {
    final old = widget.picked[i];
    final other = widget.pool.where((q) => q['type'] == old['type'] && q['level'] == old['level'] && !widget.picked.contains(q)).toList()..shuffle();
    if (other.isEmpty) return say(context, 'جایگزین هم‌سطح دیگری نیست');
    setState(() => widget.picked[i] = other.first);
  }

  Future<void> export(bool word) async {
    try {
      final rows = layout(widget.kind, widget.head, widget.picked, widget.score, key);
      final bytes = word ? toDocx(rows) : await toPdf(rows);
      final mime = word ? 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' : 'application/pdf';
      await Share.shareXFiles([XFile.fromData(bytes, mimeType: mime)], fileNameOverrides: [word ? 'azmoon.docx' : 'azmoon.pdf']);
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
