import 'package:flutter/material.dart';
import 'export.dart' show fa;
import 'logic.dart';
import 'main.dart';

double? parseFa(String s) => double.tryParse(s.replaceAllMapped(RegExp('[۰-۹]'), (m) => '${'۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!)}').replaceAll(RegExp('[٫/]'), '.'));

/// استپر با امکان تایپ مستقیم
class NumField extends StatefulWidget {
  const NumField(this.label, this.value, this.onChanged, {super.key, this.step = 1, this.min = 0, this.max = 100});
  final String label;
  final double value, step, min, max;
  final ValueChanged<double> onChanged;
  @override
  State<NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<NumField> {
  late final text = TextEditingController(text: fa(widget.value));
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (!focus.hasFocus) text.text = fa(widget.value);
    });
  }

  @override
  void didUpdateWidget(NumField old) {
    super.didUpdateWidget(old);
    if (!focus.hasFocus) text.text = fa(widget.value);
  }

  void set(double v) {
    focus.unfocus();
    final x = ((v / widget.step).round() * widget.step).clamp(widget.min, widget.max).toDouble();
    text.text = fa(x);
    widget.onChanged(x);
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(widget.label)),
        IconButton.filledTonal(onPressed: () => set(widget.value - widget.step), icon: const Icon(Icons.remove)),
        SizedBox(
          width: 60,
          child: TextField(
            controller: text,
            focusNode: focus,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (s) {
              final v = parseFa(s);
              if (v != null && v >= widget.min && v <= widget.max && (v / widget.step) % 1 == 0) widget.onChanged(v);
            },
          ),
        ),
        IconButton.filledTonal(onPressed: () => set(widget.value + widget.step), icon: const Icon(Icons.add)),
      ]);
}

class Setup extends StatefulWidget {
  const Setup(this.qs, {super.key});
  final List<Map> qs;
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  late final cfg = Config(widget.qs);
  final head = {for (final k in ['استان', 'شهرستان', 'آموزشگاه', 'دبیر', 'نوبت', 'تاریخ', 'مدت']) k: prefs.getString(k) ?? ''};
  var kind = 0;

  Widget card(String title, List<Widget> children) => Card(
      child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(title, style: Theme.of(context).textTheme.titleMedium), ...children])));

  Widget warn(String s) => Text(fa(s), style: TextStyle(color: Theme.of(context).colorScheme.error));

  String scoreText(int t) {
    if (cfg.count[t] == 0) return 'استفاده نمی‌شود';
    final start = cfg.count.take(t).fold<int>(0, (a, b) => a + b);
    final s = cfg.scores.sublist(start, start + cfg.count[t])..sort();
    final each = s.first == s.last ? fa(s.first) : '${fa(s.first)} تا ${fa(s.last)}';
    return 'هر سؤال: $each از ${fa(cfg.target)} • جمع این نوع: ${fa(s.fold<double>(0, (a, b) => a + b))}';
  }

  Future<void> make() async {
    FocusScope.of(context).unfocus();
    final result = cfg.pick();
    final notes = [
      if (cfg.mismatch) 'جمع بارم ${fa(cfg.sum)} است، نه ${fa(cfg.target)}.',
      if (result.miss > 0) 'با سؤال‌های موجود، سهم فصل‌ها یا سطح‌ها دقیقاً رعایت نشد.',
    ];
    if (notes.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('توجه'),
          content: Text(notes.join('\n')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('بازگشت')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ادامه')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    head.forEach(prefs.setString);
    final h = {...head, 'درس': '${widget.qs.first['lesson']}', 'پایه': '${widget.qs.first['grade']}'};
    if (h['مدت']!.isEmpty) h['مدت'] = '${cfg.time} دقیقه';
    go(context, Preview(result.picked, cfg.pool, h, cfg.scores, kind));
  }

  @override
  Widget build(BuildContext context) {
    final errors = cfg.errors;
    final bad = errors.isNotEmpty || cfg.mismatch;
    final colors = Theme.of(context).colorScheme;
    final names = cfg.chapter.keys.toList();
    final cc = cfg.chapterCounts, lc = cfg.levelCounts;
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیم آزمون')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          card('فصل‌ها و سهم هر فصل', [
            for (final (i, c) in names.indexed) ...[
              CheckboxListTile(
                title: Text(c),
                subtitle: Text(fa('${cc[i]} سؤال')),
                value: cfg.chapter[c]! > 0,
                onChanged: (v) => setState(() {
                  final on = names.where((k) => k == c ? v! : cfg.chapter[k]! > 0);
                  cfg.equalChapters(on.toList());
                }),
              ),
              if (cfg.chapter[c]! > 0) NumField('سهم (درصد)', cfg.chapter[c]!.toDouble(), (v) => setState(() => cfg.chapter[c] = v.toInt()), step: 1),
            ],
            if (cfg.chapterSum != 100) warn('جمع سهم‌ها: ${cfg.chapterSum}٪'),
          ]),
          card('روش بارم‌بندی', [
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: false, label: Text('خودکار')), ButtonSegment(value: true, label: Text('دستی'))],
              selected: {cfg.manual},
              onSelectionChanged: (s) => setState(() => cfg.manual = s.first),
            ),
            Text(cfg.manual ? 'عدد هر نوع، نمره‌ی واقعی هر سؤال است.' : 'عدد هر نوع فقط وزن نسبی است؛ مثلاً وزن ۲ دو برابر وزن ۱ نمره می‌گیرد. جمع دقیقاً برابر بارم کل می‌شود.'),
            NumField('بارم کل', cfg.target, (v) => setState(() => cfg.target = v), step: .25, min: 1, max: 100),
            if (cfg.mismatch) ...[
              warn('جمع فعلی: ${cfg.sum} (اختلاف با ${cfg.target}: ${(cfg.sum - cfg.target).abs()})'),
              OutlinedButton(onPressed: () => setState(() => cfg.manual = false), child: Text('تعدیل خودکار به ${fa(cfg.target)}')),
            ],
          ]),
          for (var t = 0; t < 4; t++)
            card(types[t], [
              Text(scoreText(t)),
              NumField('تعداد سؤال', cfg.count[t].toDouble(), (v) => setState(() => cfg.count[t] = v.toInt()), max: 60),
              NumField(cfg.manual ? 'نمره هر سؤال' : 'وزن نسبی', cfg.weight[t], (v) => setState(() => cfg.weight[t] = v), step: .25, min: .25, max: 10),
              Wrap(spacing: 6, children: [
                for (final v in [.5, .75, 1.0, 1.5, 2.0, 3.0]) ChoiceChip(label: Text(fa(v)), selected: cfg.weight[t] == v, onSelected: (_) => setState(() => cfg.weight[t] = v)),
              ]),
            ]),
          card('سطح دشواری', [
            for (var i = 0; i < 3; i++) ...[
              NumField('${levels[i]} (درصد)', cfg.level[i].toDouble(), (v) => setState(() => cfg.level[i] = v.toInt()), step: 5),
              Text(fa('≈ ${lc[i]} سؤال از ${cfg.total}')),
            ],
            if (cfg.levelSum != 100) warn('جمع درصدها: ${cfg.levelSum}٪'),
          ]),
          card('چهارگزینه‌ای‌ها', [
            SwitchListTile(title: const Text('توزیع متوازن کلید'), value: cfg.balanceKey, onChanged: (v) => setState(() => cfg.balanceKey = v)),
            SwitchListTile(title: const Text('بدون «همه موارد» و «هیچ‌کدام»'), value: cfg.noAllNone, onChanged: (v) => setState(() => cfg.noAllNone = v)),
          ]),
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
      bottomNavigationBar: SafeArea(
        child: Container(
          color: bad ? colors.errorContainer : colors.surfaceContainerHighest,
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(fa('تعداد: ${cfg.total} سؤال | جمع بارم: ${fa(cfg.sum)} از ${fa(cfg.target)} | زمان: ${cfg.time} دقیقه'), textAlign: TextAlign.center),
            if (errors.isNotEmpty) warn(errors.first),
            Row(children: [
              if (bad) TextButton(onPressed: () => setState(cfg.autofix), child: const Text('اصلاح خودکار')),
              Expanded(child: FilledButton(onPressed: errors.isEmpty ? make : null, child: const Text('ساخت آزمون'))),
            ]),
          ]),
        ),
      ),
    );
  }
}
