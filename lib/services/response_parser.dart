import 'dart:convert';

import '../core/errors.dart';
import '../models/project_file.dart';

/// يحوّل رد النموذج (### FILE: path + كتلة كود، مع مرونة في صيغ العناوين القريبة) إلى ملفات مشروع.
class ResponseParser {
  ResponseParser._();

  /// يطابق صيغ العناوين الشائعة التي قد يُرجعها الذكاء الاصطناعي:
  /// - `### FILE: lib/main.dart`
  /// - `## FILE: lib/main.dart` أو `# file: lib/main.dart`
  /// - `**FILE:** lib/main.dart` أو `**File: lib/main.dart**`
  /// - `### **FILE:** lib/main.dart`
  /// - `### الملف: lib/main.dart` أو `FILE: lib/main.dart`
  static final RegExp _header = RegExp(
    r'^\s*(?:#{1,6}\s*)?(?:\*\*\s*)?(?:FILE|الملف)(?:\s*\*\*)?\s*:\s*(?:\*\*\s*)?(.+?)(?:\s*\*\*)?\s*$',
    caseSensitive: false,
  );

  static List<ProjectFile> parse(String response) {
    final lines = const LineSplitter().convert(response);
    final contents = <String, String>{};
    var truncated = false;
    var i = 0;
    while (i < lines.length) {
      final m = _header.firstMatch(lines[i]);
      if (m == null) {
        i++;
        continue;
      }
      final rawPath = m.group(1)!.replaceAll('**', '');
      final path = cleanPath(rawPath);
      i++;
      while (i < lines.length && lines[i].trim().isEmpty) {
        i++;
      }
      if (i >= lines.length || !lines[i].trimLeft().startsWith('```')) {
        continue;
      }
      i++;
      final buf = <String>[];
      var closed = false;
      while (i < lines.length) {
        if (lines[i].trim() == '```') {
          closed = true;
          i++;
          break;
        }
        buf.add(lines[i]);
        i++;
      }
      if (!closed) truncated = true;
      if (path != null) contents[path] = '${buf.join('\n')}\n';
    }
    if (contents.isEmpty) {
      throw const FactoryException(
        'لم يُرجع النموذج أي ملفات بالصيغة المطلوبة. أعد المحاولة أو غيّر الوصف.',
      );
    }
    if (truncated) {
      throw const FactoryException(
        'الرد مقطوع قبل اكتمال الملفات (تجاوز حد الطول). بسّط الفكرة وأعد المحاولة.',
      );
    }
    return contents.entries
        .map((e) => ProjectFile.text(e.key, e.value))
        .toList();
  }

  /// تنظيف المسار: يرفض المسارات المطلقة والخروج من الجذر.
  static String? cleanPath(String raw) {
    var p = raw.trim();
    p = p.replaceAll('**', '').replaceAll('`', '').replaceAll('"', '').replaceAll("'", '');
    p = p.replaceAll('\\', '/');
    while (p.startsWith('./')) {
      p = p.substring(2);
    }
    if (p.isEmpty || p.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(p)) {
      return null;
    }
    final parts = p.split('/');
    if (parts.any((s) => s == '..' || s.isEmpty)) return null;
    return p;
  }
}
