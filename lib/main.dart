import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const dots = '~'; // سطر خط‌چین پاسخ
const pages = '{p}';

/// هر خط یک یا دو ستون دارد؛ ستون اول سمت راست است
class C {
  final List<List<String>> lines;
  final bool center;
  C(String text, {this.center = false}) : lines = text.split('\n').map((s) => [s]).toList();
  C.lines(this.lines, {this.center = false});
}

class R {
  final List<C> cells;
  final List<int> w;
  R(this.cells, this.w);
}

String fa(Object s) => '$s'
    .replaceAll(RegExp(r'\.0\b'), '')
    .replaceAllMapped(RegExp(r'(\d)\.(\d)'), (m) => '${m[1]}٫${m[2]}')
    .replaceAllMapped(RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);

/// بارم‌ها را طوری تقسیم می‌کند که جمعشان دقیقاً برابر total شود (گام ۰٫۲۵)
List<double> share(List<double> weights, double total) {
  final sum = weights.fold(0.0, (a, b) => a + b);
  final units = weights.map((w) => (w / sum * total * 4).round().clamp(1, 1000)).toList();
  var diff = (total * 4).round() - units.fold<int>(0, (a, b) => a + b);
  for (var i = units.length - 1, miss = 0; diff != 0 && miss < units.length; i = (i - 1 + units.length) % units.length) {
    if (diff > 0 || units[i] > 1) {
      units[i] += diff.sign;
      diff -= diff.sign;
      miss = 0;
    } else {
      miss++;
    }
  }
  return units.map((u) => u / 4).toList();
}

List<R> layout(int kind, Map<String, String> h, List<Map> qs, List<double> scores, bool key) {
  String v(String k) => (h[k] ?? '').trim().isEmpty ? '..............' : h[k]!.trim();
  final province = 'اداره کل آموزش و پرورش استان ${v('استان')}';
  final county = 'مدیریت آموزش و پرورش شهرستان ${v('شهرستان')}';
  const e = ' ..............';
  final rows = <R>[];
  if (kind == 0) {
    rows.add(R([
      C('نام:$e\nنام خانوادگی:$e\nنام پدر:$e\nنام درس: ${v('درس')}\nپایه: ${v('پایه')}'),
      C('بسمه تعالی\n$province\n$county\nآموزشگاه ${v('آموزشگاه')}\nنوبت: ${v('نوبت')}', center: true),
      C('تاریخ امتحان: ${v('تاریخ')}\nساعت شروع:$e\nمدت امتحان: ${v('مدت')}\nتعداد سؤال: ${qs.length}\nتعداد صفحه: $pages'),
      C('\nمهر\nآموزشگاه', center: true),
    ], [152, 201, 128, 58]));
    rows.add(R([C('تصحیح\nنام دبیر: ${v('دبیر')}\nتاریخ و امضا:'), C('نمره به عدد:\nنمره به حروف:'), C('تجدید نظر\nنام دبیر:\nتاریخ و امضا:'), C('نمره به عدد:\nنمره به حروف:')], [135, 135, 135, 134]));
  } else if (kind == 1) {
    rows.add(R([
      C('نام و نام خانوادگی:$e\nنام پدر:$e\nشماره دانش‌آموزی:$e\nنام کلاس:$e\nپایه: ${v('پایه')}\nنام دبیر: ${v('دبیر')}'),
      C('بسمه تعالی\nوزارت آموزش و پرورش\n$province\n$county\nآموزشگاه ${v('آموزشگاه')}', center: true),
      C('نوبت امتحان: ${v('نوبت')}\nتاریخ امتحان: ${v('تاریخ')}\nزمان پاسخگویی: ${v('مدت')}\nساعت شروع:$e\nتعداد صفحه: $pages'),
    ], [180, 219, 140]));
  } else {
    rows.add(R([
      C('نام و نام خانوادگی:$e\nکلاس:$e\nپایه: ${v('پایه')}'),
      C('بسمه تعالی\nآموزشگاه ${v('آموزشگاه')}\nآزمون مستمر ${v('درس')}', center: true),
      C('تاریخ: ${v('تاریخ')}\nمدت: ${v('مدت')}\nنام دبیر: ${v('دبیر')}'),
    ], [190, 199, 150]));
  }
  const w = [36, 455, 48];
  rows.add(R([C('ردیف', center: true), C(key ? 'پاسخ‌نامه' : 'متن سؤالات', center: true), C('بارم', center: true)], w));
  const titles = {
    'صحیح و غلط': 'درستی یا نادرستی جمله‌ها را مشخص کنید.',
    'جای خالی': 'جاهای خالی را کامل کنید.',
    'چهارگزینه‌ای': 'گزینه‌ی درست را انتخاب کنید.',
    'تشریحی': 'به پرسش زیر پاسخ دهید.',
  };
  const abc = ['الف', 'ب', 'پ', 'ت', 'ث', 'ج', 'چ', 'ح'];
  var n = 0;
  for (final t in titles.keys) {
    final ids = [for (var i = 0; i < qs.length; i++) if (qs[i]['type'] == t) i];
    final size = t == 'تشریحی' ? 1 : t == 'چهارگزینه‌ای' ? 4 : 8;
    for (var s = 0; s < ids.length; s += size) {
      final part = ids.skip(s).take(size).toList();
      final lines = <List<String>>[if (size > 1) [titles[t]!]];
      for (var j = 0; j < part.length; j++) {
        final q = qs[part[j]];
        final head = size > 1 ? '${abc[j]}) ${q['q']}' : '${q['q']}';
        lines.add([t == 'صحیح و غلط' && !key ? '$head     ص ○     غ ○' : head]);
        if (key) {
          lines.add(['پاسخ: ${q['answer']}']);
        } else if (t == 'چهارگزینه‌ای') {
          final o = (q['options'] as List).map((x) => '○ $x').toList();
          if (o.every((x) => x.length < 34)) {
            for (var k = 0; k < o.length; k += 2) {
              lines.add(o.sublist(k, (k + 2).clamp(0, o.length)));
            }
          } else {
            lines.addAll(o.map((x) => [x]));
          }
        } else if (t == 'تشریحی') {
          lines.addAll([[dots], [dots], [dots]]);
        }
      }
      final sum = part.fold(0.0, (a, i) => a + scores[i]);
      rows.add(R([C('${++n}', center: true), C.lines(lines), C('$sum', center: true)], w));
    }
  }
  rows.add(R([C(''), C('موفق باشید — جمع بارم'), C('${scores.fold(0.0, (a, b) => a + b)}', center: true)], w));
  return rows;
}

var _fontReady = false;
Future<void> _loadFont() async {
  if (_fontReady) return;
  ByteData data;
  try {
    data = await rootBundle.load('assets/nazanin.ttf');
  } catch (_) {
    data = await rootBundle.load('assets/font.ttf');
  }
  await (FontLoader('exam')..addFont(Future.value(data))).load();
  _fontReady = true;
}

TextPainter _text(String s, double width, bool center) => TextPainter(
      text: TextSpan(text: fa(s), style: const TextStyle(fontFamily: 'exam', fontSize: 11.5, height: 1.7, color: Colors.black)),
      textDirection: TextDirection.rtl,
      textAlign: center ? TextAlign.center : TextAlign.start,
    )..layout(minWidth: width, maxWidth: width);

/// ارتفاع خانه را برمی‌گرداند و اگر canvas داده شود آن را رسم می‌کند
double _cell(C c, double left, double top, double width, Canvas? canvas) {
  var y = top + 4;
  final inner = width - 10;
  for (final line in c.lines) {
    if (line.first == dots) {
      for (var x = left + 8; canvas != null && x < left + width - 8; x += 5) {
        canvas.drawCircle(Offset(x, y + 16), .6, Paint());
      }
      y += 22;
      continue;
    }
    final part = inner / line.length;
    var h = 0.0;
    for (var i = 0; i < line.length; i++) {
      final p = _text(line[i], part, c.center);
      if (canvas != null) p.paint(canvas, Offset(left + 5 + part * (line.length - 1 - i), y));
      if (p.height > h) h = p.height;
    }
    y += h;
  }
  return y - top + 4;
}

Future<Uint8List> toPdf(List<R> rows) async {
  await _loadFont();
  const pageW = 595.0, pageH = 842.0, margin = 28.0, scale = 200 / 72;
  double height(R r) {
    var h = 0.0;
    for (var i = 0; i < r.cells.length; i++) {
      final x = _cell(r.cells[i], 0, 0, r.w[i].toDouble(), null);
      if (x > h) h = x;
    }
    return h;
  }

  final sheets = <List<R>>[[]];
  var used = margin;
  for (final r in rows) {
    final h = height(r);
    if (used + h > pageH - margin - 20 && sheets.last.isNotEmpty) {
      sheets.add([]);
      used = margin;
    }
    sheets.last.add(r);
    used += h;
  }

  final doc = pw.Document();
  for (var n = 0; n < sheets.length; n++) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(scale);
    canvas.drawRect(const Rect.fromLTWH(0, 0, pageW, pageH), Paint()..color = Colors.white);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    var y = margin;
    for (final r in sheets[n]) {
      final h = height(r);
      var x = pageW - margin;
      for (var i = 0; i < r.cells.length; i++) {
        x -= r.w[i];
        final c = C.lines([for (final l in r.cells[i].lines) [for (final s in l) s.replaceAll(pages, '${sheets.length}')]], center: r.cells[i].center);
        _cell(c, x, y, r.w[i].toDouble(), canvas);
        canvas.drawRect(Rect.fromLTWH(x, y, r.w[i].toDouble(), h), border);
      }
      y += h;
    }
    _text('صفحه ${n + 1} از ${sheets.length}', pageW, true).paint(canvas, const Offset(0, pageH - 30));
    final w = (pageW * scale).round(), hh = (pageH * scale).round();
    final image = await rec.endRecording().toImage(w, hh);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    final raw = pw.RawImage(bytes: data!.buffer.asUint8List(), width: w, height: hh);
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero, build: (_) => pw.Image(raw, fit: pw.BoxFit.fill)));
  }
  return doc.save();
}

Uint8List toDocx(List<R> rows) {
  const ns = 'http://schemas.openxmlformats.org';
  String esc(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s);
  const rpr = '<w:rPr><w:rFonts w:ascii="B Nazanin" w:hAnsi="B Nazanin" w:cs="B Nazanin"/><w:rtl/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr>';
  String run(String t) => '<w:r>$rpr<w:t xml:space="preserve">${esc(t)}</w:t></w:r>';
  String field(String f) => '<w:fldSimple w:instr="$f"><w:r>$rpr<w:t>1</w:t></w:r></w:fldSimple>';
  String para(List<String> l, bool center, int width) {
    final tab = l.length > 1 ? '<w:tabs><w:tab w:val="start" w:pos="${width * 10}"/></w:tabs>' : '';
    final text = l.first == dots ? '.' * 120 : l.map(fa).join('\t');
    final body = text.split('\t').map((s) => s.split(pages).map(run).join(field('NUMPAGES'))).join('<w:r><w:tab/></w:r>');
    return '<w:p><w:pPr>$tab<w:bidi/><w:spacing w:after="0"/><w:jc w:val="${center ? 'center' : 'start'}"/></w:pPr>$body</w:p>';
  }

  final border = ['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((s) => '<w:$s w:val="single" w:sz="8"/>').join();
  final body = StringBuffer();
  for (final r in rows) {
    final ws = r.w.map((x) => x * 20).toList();
    body.write('<w:tbl><w:tblPr><w:bidiVisual/><w:tblW w:w="${ws.fold(0, (a, b) => a + b)}" w:type="dxa"/><w:tblBorders>$border</w:tblBorders><w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid>${ws.map((x) => '<w:gridCol w:w="$x"/>').join()}</w:tblGrid><w:tr><w:trPr><w:cantSplit/></w:trPr>');
    for (var i = 0; i < r.cells.length; i++) {
      final c = r.cells[i];
      body.write('<w:tc><w:tcPr><w:tcW w:w="${ws[i]}" w:type="dxa"/></w:tcPr>${c.lines.map((l) => para(l, c.center, r.w[i])).join()}</w:tc>');
    }
    body.write('</w:tr></w:tbl><w:p><w:pPr><w:spacing w:after="0" w:line="20" w:lineRule="exact"/></w:pPr></w:p>');
  }
  const type = 'application/vnd.openxmlformats-officedocument.wordprocessingml';
  final files = {
    '[Content_Types].xml': '<Types xmlns="$ns/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/word/document.xml" ContentType="$type.document.main+xml"/><Override PartName="/word/footer1.xml" ContentType="$type.footer+xml"/></Types>',
    '_rels/.rels': '<Relationships xmlns="$ns/package/2006/relationships"><Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
    'word/_rels/document.xml.rels': '<Relationships xmlns="$ns/package/2006/relationships"><Relationship Id="rId2" Type="$ns/officeDocument/2006/relationships/footer" Target="footer1.xml"/></Relationships>',
    'word/footer1.xml': '<w:ftr xmlns:w="$ns/wordprocessingml/2006/main"><w:p><w:pPr><w:bidi/><w:jc w:val="center"/></w:pPr>${run('صفحه ')}${field('PAGE')}</w:p></w:ftr>',
    'word/document.xml': '<w:document xmlns:w="$ns/wordprocessingml/2006/main" xmlns:r="$ns/officeDocument/2006/relationships"><w:body>$body<w:sectPr><w:footerReference w:type="default" r:id="rId2"/><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="567" w:right="560" w:bottom="567" w:left="560" w:footer="300"/></w:sectPr></w:body></w:document>',
  };
  final a = Archive();
  files.forEach((name, text) {
    final b = utf8.encode(text);
    a.addFile(ArchiveFile(name, b.length, b));
  });
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}
