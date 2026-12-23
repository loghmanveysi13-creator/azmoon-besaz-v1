import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// یک سطر جدول؛ خانه‌ی اول سمت راست است
class R {
  final List<String> cells;
  final List<int> w;
  R(this.cells, this.w);
}

List<R> layout(int kind, Map<String, String> h, List<Map> qs, Map<String, double> score, bool key) {
  String v(String k) => h[k] ?? '';
  final province = 'اداره کل آموزش و پرورش استان ${v('استان')}';
  final county = 'مدیریت آموزش و پرورش شهرستان ${v('شهرستان')}';
  final rows = <R>[];
  if (kind == 0) {
    rows.add(R([
      'نام:\nنام خانوادگی:\nنام پدر:\nنام درس: ${v('درس')}\nپایه: ${v('پایه')}',
      'بسمه تعالی\n$province\n$county\nآموزشگاه ${v('آموزشگاه')}\nنوبت: ${v('نوبت')}',
      'تاریخ امتحان: ${v('تاریخ')}\nساعت شروع:\nمدت امتحان: ${v('مدت')}\nتعداد سؤال: ${qs.length}\nتعداد صفحه:',
      'مهر\nآموزشگاه'
    ], [3000, 4000, 2500, 900]));
    rows.add(R(['تصحیح\nنام دبیر:\nتاریخ و امضا:', 'نمره به عدد:\nنمره به حروف:', 'تجدید نظر\nنام دبیر:\nتاریخ و امضا:', 'نمره به عدد:\nنمره به حروف:'], [2600, 2600, 2600, 2600]));
  } else if (kind == 1) {
    rows.add(R([
      'نام و نام خانوادگی:\nنام پدر:\nشماره دانش‌آموزی:\nنام کلاس:\nپایه: ${v('پایه')}   نام دبیر: ${v('دبیر')}',
      'بسمه تعالی\nوزارت آموزش و پرورش\n$province\n$county\nآموزشگاه ${v('آموزشگاه')}',
      'نوبت امتحان: ${v('نوبت')}\nتاریخ امتحان: ${v('تاریخ')}\nزمان پاسخگویی: ${v('مدت')}\nساعت شروع:\nتعداد صفحه:'
    ], [3400, 4200, 2800]));
  } else {
    rows.add(R([
      'نام و نام خانوادگی:\nکلاس:\nپایه: ${v('پایه')}',
      'بسمه تعالی\nآموزشگاه ${v('آموزشگاه')}\nآزمون مستمر ${v('درس')}',
      'تاریخ: ${v('تاریخ')}\nمدت: ${v('مدت')}\nنام دبیر: ${v('دبیر')}'
    ], [3600, 3800, 3000]));
  }
  const w = [700, 8800, 900];
  rows.add(R(['ردیف', key ? 'پاسخ‌نامه' : 'متن سؤالات', 'بارم'], w));
  const titles = {
    'صحیح و غلط': 'درستی یا نادرستی جمله‌ها را مشخص کنید.',
    'جای خالی': 'جاهای خالی را کامل کنید.',
    'چهارگزینه‌ای': 'گزینه‌ی درست را انتخاب کنید.',
    'تشریحی': 'به پرسش‌ها پاسخ دهید.'
  };
  const abc = ['الف', 'ب', 'پ', 'ت', 'ث', 'ج', 'چ', 'ح'];
  var n = 0;
  var total = 0.0;
  for (final t in titles.keys) {
    final list = qs.where((q) => q['type'] == t).toList();
    for (var s = 0; s < list.length; s += 8) {
      final part = list.skip(s).take(8).toList();
      final sum = part.length * score[t]!;
      total += sum;
      final lines = [titles[t]!];
      for (var i = 0; i < part.length; i++) {
        final q = part[i];
        var line = '${abc[i]}) ${q['q']}';
        if (key) {
          line += '\n     پاسخ: ${q['answer']}';
        } else if (t == 'صحیح و غلط') {
          line += '    ص ○   غ ○';
        } else if (t == 'چهارگزینه‌ای') {
          line += '\n     ${(q['options'] as List).map((o) => '○ $o').join('     ')}';
        } else if (t == 'تشریحی') {
          line += '\n\n\n';
        }
        lines.add(line);
      }
      rows.add(R(['${++n}', lines.join('\n'), '$sum'], w));
    }
  }
  rows.add(R(['', 'موفق باشید — جمع بارم', '$total'], w));
  return rows;
}

Future<Uint8List> toPdf(List<R> rows) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/font.ttf'));
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    textDirection: pw.TextDirection.rtl,
    theme: pw.ThemeData.withFont(base: font, bold: font),
    build: (_) => [
      for (final r in rows)
        pw.Table(
          border: pw.TableBorder.all(width: .8),
          columnWidths: {for (var i = 0; i < r.w.length; i++) i: pw.FlexColumnWidth(r.w.reversed.elementAt(i).toDouble())},
          children: [
            pw.TableRow(children: [
              for (final c in r.cells.reversed)
                pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text(c, textDirection: pw.TextDirection.rtl, style: const pw.TextStyle(fontSize: 10, lineSpacing: 4))),
            ])
          ],
        ),
    ],
  ));
  return doc.save();
}

Uint8List toDocx(List<R> rows) {
  String esc(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s);
  String para(String t) => '<w:p><w:pPr><w:bidi/></w:pPr><w:r><w:rPr><w:rFonts w:ascii="B Nazanin" w:hAnsi="B Nazanin" w:cs="B Nazanin"/><w:rtl/><w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr><w:t xml:space="preserve">${esc(t)}</w:t></w:r></w:p>';
  final border = ['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((s) => '<w:$s w:val="single" w:sz="8"/>').join();
  final body = StringBuffer();
  for (final r in rows) {
    body.write('<w:tbl><w:tblPr><w:bidiVisual/><w:tblW w:w="10400" w:type="dxa"/><w:tblBorders>$border</w:tblBorders><w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid>${r.w.map((x) => '<w:gridCol w:w="$x"/>').join()}</w:tblGrid><w:tr>');
    for (var i = 0; i < r.cells.length; i++) {
      body.write('<w:tc><w:tcPr><w:tcW w:w="${r.w[i]}" w:type="dxa"/></w:tcPr>${r.cells[i].split('\n').map(para).join()}</w:tc>');
    }
    // پاراگراف ریز بین جدول‌ها تا در هم ادغام نشوند
    body.write('</w:tr></w:tbl><w:p><w:pPr><w:spacing w:after="0" w:line="20" w:lineRule="exact"/></w:pPr></w:p>');
  }
  const ns = 'http://schemas.openxmlformats.org';
  final files = {
    '[Content_Types].xml': '<Types xmlns="$ns/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
    '_rels/.rels': '<Relationships xmlns="$ns/package/2006/relationships"><Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
    'word/document.xml': '<w:document xmlns:w="$ns/wordprocessingml/2006/main"><w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="567" w:right="700" w:bottom="567" w:left="700"/></w:sectPr></w:body></w:document>',
  };
  final a = Archive();
  files.forEach((name, text) {
    final b = utf8.encode(text);
    a.addFile(ArchiveFile(name, b.length, b));
  });
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}
