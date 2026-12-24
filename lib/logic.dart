import 'dart:math';
import 'export.dart' show share;

const types = ['چهارگزینه‌ای', 'صحیح و غلط', 'جای خالی', 'تشریحی'];
const levels = ['آسان', 'متوسط', 'سخت'];
const minutes = [1.0, .5, .75, 4.0];

/// تقسیم total به نسبت وزن‌ها با عدد صحیح (جمع همیشه برابر total)
List<int> apportion(List<int> w, int total) {
  final sum = w.fold<int>(0, (a, b) => a + b);
  if (sum == 0) return List.filled(w.length, 0);
  final out = [for (final x in w) x * total ~/ sum];
  final order = List.generate(w.length, (i) => i)..sort((a, b) => (w[b] * total % sum).compareTo(w[a] * total % sum));
  var rest = total - out.fold<int>(0, (a, b) => a + b);
  for (var i = 0; i < rest; i++) {
    out[order[i]]++;
  }
  return out;
}

class Config {
  Config(this.bank) {
    for (final q in bank) {
      chapter[q['chapter'] as String] = 0;
    }
    equalChapters();
  }
  final List<Map> bank;
  final chapter = <String, int>{}; // درصد؛ صفر یعنی انتخاب نشده
  final count = [4, 4, 4, 4];
  final weight = [1.0, .5, .75, 2.0];
  final level = [30, 50, 20];
  double target = 20;
  bool manual = false, balanceKey = true, noAllNone = true;

  void equalChapters([Iterable<String>? only]) {
    final names = (only ?? chapter.keys).toList();
    final parts = apportion(List.filled(names.length, 1), 100);
    chapter.updateAll((k, v) => names.contains(k) ? parts[names.indexOf(k)] : 0);
  }

  int get total => count.fold(0, (a, b) => a + b);
  int get chapterSum => chapter.values.fold(0, (a, b) => a + b);
  int get levelSum => level.fold(0, (a, b) => a + b);
  int get time => List.generate(4, (i) => count[i] * minutes[i]).fold<double>(0, (a, b) => a + b).ceil();
  List<int> get levelCounts => apportion(level, total);
  List<int> get chapterCounts => apportion(chapter.values.toList(), total);
  bool get feasible => total > 0 && target > 0 && total * .25 <= target;

  /// بارم هر سؤال به ترتیب نوع‌ها
  List<double> get scores {
    final w = [for (var t = 0; t < 4; t++) ...List.filled(count[t], weight[t])];
    if (manual || !feasible) return w;
    return share(w, target);
  }

  double get sum => scores.fold(0, (a, b) => a + b);
  bool get mismatch => manual && (sum - target).abs() > .001;

  List<Map> get pool => bank.where((q) {
        if ((chapter[q['chapter']] ?? 0) == 0) return false;
        return !noAllNone || !(q['options'] as List).any((o) => '$o'.contains('همه موارد') || '$o'.contains('هیچ‌کدام'));
      }).toList();

  /// خطاهایی که ساخت آزمون را متوقف می‌کنند
  List<String> get errors {
    final p = pool;
    return [
      if (total == 0) 'تعداد سؤال صفر است',
      if (chapterSum != 100) 'جمع سهم فصل‌ها $chapterSum٪ است (باید ۱۰۰٪ باشد)',
      if (levelSum != 100) 'جمع سطح‌ها $levelSum٪ است (باید ۱۰۰٪ باشد)',
      if (total > 0 && !manual && !feasible) 'بارم کل برای این تعداد سؤال کافی نیست',
      for (var t = 0; t < 4; t++)
        if (count[t] > p.where((q) => q['type'] == types[t]).length) 'سؤال «${types[t]}» کافی نیست',
    ];
  }

  void autofix() {
    final on = chapter.keys.where((k) => chapter[k]! > 0).toList();
    final names = on.isEmpty ? chapter.keys.toList() : on;
    if (chapterSum != 100) {
      final old = [for (final k in names) chapter[k]!];
      final parts = apportion(old.every((x) => x == 0) ? List.filled(names.length, 1) : old, 100);
      for (var i = 0; i < names.length; i++) {
        chapter[names[i]] = parts[i];
      }
    }
    if (levelSum != 100) level.setAll(0, apportion(levelSum == 0 ? [30, 50, 20] : level, 100));
    final p = pool;
    for (var t = 0; t < 4; t++) {
      count[t] = min(count[t], p.where((q) => q['type'] == types[t]).length);
    }
    if (mismatch) manual = false; // ضرایب دستی به‌عنوان وزن نسبی استفاده می‌شوند
    if (!manual && total * .25 > target) target = (total * .25).ceilToDouble();
  }

  /// انتخاب تصادفی؛ بهترین ترکیب از ۲۰۰ تلاش. miss = میزان دور ماندن از سهم‌ها
  ({List<Map> picked, int miss}) pick() {
    final p = pool;
    var best = <Map>[];
    var bestMiss = 1 << 30;
    for (var run = 0; run < 200 && bestMiss > 0; run++) {
      final names = chapter.keys.toList();
      final cc = chapterCounts, lc = levelCounts;
      final needC = {for (var i = 0; i < names.length; i++) names[i]: cc[i]};
      final needL = {for (var i = 0; i < 3; i++) levels[i]: lc[i]};
      final out = <Map>[];
      var miss = 0;
      p.shuffle();
      for (var t = 0; t < 4; t++) {
        final list = p.where((q) => q['type'] == types[t]).toList();
        for (var n = 0; n < count[t] && list.isNotEmpty; n++) {
          int rank(Map q) => (needC[q['chapter']]! > 0 ? 2 : 0) + (needL[q['level']]! > 0 ? 1 : 0);
          var j = 0;
          for (var i = 1; i < list.length; i++) {
            if (rank(list[i]) > rank(list[j])) j = i;
          }
          final q = list.removeAt(j);
          miss += 3 - rank(q);
          needC[q['chapter'] as String] = needC[q['chapter']]! - 1;
          needL[q['level'] as String] = needL[q['level']]! - 1;
          out.add(q);
        }
      }
      if (miss < bestMiss) {
        best = out;
        bestMiss = miss;
      }
    }
    return (picked: balanceKey ? _balance(best) : best, miss: bestMiss);
  }

  /// پاسخ درست را به‌طور مساوی بین جایگاه گزینه‌ها پخش می‌کند
  List<Map> _balance(List<Map> qs) {
    final slots = [0, 1, 2, 3]..shuffle();
    var n = 0;
    return qs.map((q) {
      if (q['type'] != types[0]) return q;
      final o = List.of(q['options'] as List)..remove(q['answer']);
      o.insert(min(slots[n++ % 4], o.length), q['answer']);
      return {...q, 'options': o};
    }).toList();
  }
}
