import 'package:flutter/services.dart' show rootBundle;
import '../model/questionnaire_models.dart';

/// Báo cáo kiểm định tính toàn vẹn của gói câu hỏi
class ValidationReport {
  final bool isValid;
  final int totalQuestions;
  final List<String> errors;
  final List<String> warnings;

  const ValidationReport({
    required this.isValid,
    required this.totalQuestions,
    this.errors = const <String>[],
    this.warnings = const <String>[],
  });
}

/// =========================================================================
/// BỘ PHÂN TÍCH VÀ NẠP GÓI CÂU HỎI ĐỘNG (DYNAMIC QUESTION PACK LOADER)
/// =========================================================================
/// - Đọc và chuyển hóa dữ liệu JSON thành các thực thể Struct/Class tầng sâu.
/// - Hỗ trợ cả định dạng JSON tối giản:
///   [ { "cauhoi": "", "luachon": [ { "noidung": "", "trongso": "" } ] } ]
///   lẫn định dạng lâm sàng mở rộng (nhóm, trọng số câu hỏi, số câu tối đa, tag).
/// - Parser thuần Dart siêu nhẹ, không phụ thuộc thư viện bên ngoài.
class QuestionPackLoader {
  const QuestionPackLoader._();

  /// Nạp từ chuỗi JSON thô
  static List<Question> parse(String jsonString) {
    final trimmed = jsonString.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('[')) {
      return const <Question>[];
    }

    final questions = <Question>[];
    final questionObjects = splitJsonArrayObjects(trimmed);

    for (var qIndex = 0; qIndex < questionObjects.length; qIndex++) {
      final qObjStr = questionObjects[qIndex];
      final qMap = parseJsonObjectSimple(qObjStr);

      final rawCauHoi =
          qMap['cauhoi'] ?? qMap['content'] ?? qMap['title'] ?? '';
      if (rawCauHoi.trim().isEmpty) continue;

      final rawId = qMap['id'] ?? 'Q_${qIndex + 1}';
      final rawTrongSo = _parseSafeDouble(
        qMap['trongso'] ?? qMap['trongso_cauhoi'] ?? qMap['weight'],
        1.0,
      );
      final rawMaxSelect = _parseSafeInt(
        qMap['so_cau_toi_da'] ?? qMap['soCauToiDa'] ?? qMap['maxSelect'],
        1,
      );
      final rawNhomStr = qMap['nhom'] ?? qMap['section'] ?? 'SYSTEMIC';
      final section = _parseSection(rawNhomStr);

      final rawLuachonStr = qMap['luachon'] ?? qMap['options'] ?? '[]';
      final optionObjects = splitJsonArrayObjects(rawLuachonStr);
      final options = <AnswerOption>[];

      for (var optIndex = 0; optIndex < optionObjects.length; optIndex++) {
        final optObjStr = optionObjects[optIndex];
        final optMap = parseJsonObjectSimple(optObjStr);
        final rawNoiDung =
            optMap['noidung'] ?? optMap['text'] ?? optMap['content'] ?? '';
        if (rawNoiDung.trim().isEmpty) continue;

        final optId = optMap['id'] ?? '${rawId}_OPT_${optIndex + 1}';
        final optTrongSo = _parseSafeDouble(
          optMap['trongso'] ?? optMap['weight'],
          0.0,
        );
        final optTag = optMap['tag'] ?? optMap['clinicalTag'] ?? '';
        final optDocQuyen = _parseSafeBool(
          optMap['doc_quyen'] ?? optMap['isExclusiveNone'],
        );
        final optChiTiet = _parseSafeBool(
          optMap['nhap_chi_tiet'] ?? optMap['requiresDetail'],
        );

        options.add(
          AnswerOption(
            id: optId,
            noidung: rawNoiDung,
            trongso: optTrongSo,
            clinicalTag: optTag,
            isExclusiveNone: optDocQuyen,
            requiresDetail: optChiTiet,
          ),
        );
      }

      if (options.isNotEmpty) {
        questions.add(
          Question(
            id: rawId,
            cauhoi: rawCauHoi,
            nhom: section,
            luachon: options,
            trongso: rawTrongSo,
            soCauToiDa: rawMaxSelect,
          ),
        );
      }
    }

    return questions;
  }

  /// Nạp gói câu hỏi từ Flutter AssetBundle
  static Future<List<Question>> loadFromAssets([
    String assetPath = 'assets/questionnaire_pack.json',
  ]) async {
    final jsonText = await rootBundle.loadString(assetPath);
    final parsed = parse(jsonText);
    assert(parsed.isNotEmpty, 'Gói câu hỏi từ $assetPath không được rỗng');
    return parsed;
  }

  /// Kiểm định tính toàn vẹn của bộ câu hỏi (Validation benchmark)
  static ValidationReport validatePack(List<Question> questions) {
    final errors = <String>[];
    final warnings = <String>[];
    final idSet = <String>{};

    if (questions.isEmpty) {
      errors.add('Bộ câu hỏi rỗng, không tìm thấy câu hỏi nào.');
      return ValidationReport(
        isValid: false,
        totalQuestions: 0,
        errors: errors,
        warnings: warnings,
      );
    }

    for (var idx = 0; idx < questions.length; idx++) {
      final q = questions[idx];
      if (q.id.trim().isEmpty) {
        errors.add('Câu hỏi tại vị trí $idx có ID rỗng.');
      } else if (!idSet.add(q.id)) {
        errors.add("Phát hiện ID câu hỏi bị trùng lặp: '${q.id}' tại vị trí $idx.");
      }

      if (q.cauhoi.trim().isEmpty) {
        errors.add("Nội dung câu hỏi '${q.id}' bị rỗng.");
      }

      if (q.luachon.length < 2) {
        errors.add(
          "Câu hỏi '${q.id}' có ít hơn 2 lựa chọn (${q.luachon.length} lựa chọn).",
        );
      }

      if (q.soCauToiDa < 1) {
        errors.add("Câu hỏi '${q.id}' có soCauToiDa < 1 (${q.soCauToiDa}).");
      }

      if (q.soCauToiDa > q.luachon.length) {
        warnings.add(
          "Câu hỏi '${q.id}' có soCauToiDa (${q.soCauToiDa}) lớn hơn số lựa chọn hiện có (${q.luachon.length}).",
        );
      }

      final optIdSet = <String>{};
      for (final opt in q.luachon) {
        if (opt.noidung.trim().isEmpty) {
          errors.add("Câu hỏi '${q.id}' có một lựa chọn bị rỗng nội dung.");
        }
        if (!optIdSet.add(opt.id)) {
          errors.add(
            "Câu hỏi '${q.id}' có ID lựa chọn bị trùng lặp: '${opt.id}'.",
          );
        }
      }
    }

    return ValidationReport(
      isValid: errors.isEmpty,
      totalQuestions: questions.length,
      errors: errors,
      warnings: warnings,
    );
  }

  static QuestionSection _parseSection(String raw) {
    switch (raw.toUpperCase().trim()) {
      case 'SYSTEMIC':
      case 'TOAN_THAN':
      case 'TIEN_SU_TOAN_THAN':
        return QuestionSection.systemic;
      case 'HYGIENE':
      case 'VE_SINH':
      case 'THOI_QUEN_VE_SINH':
        return QuestionSection.hygiene;
      case 'ODOR':
      case 'MUI':
      case 'TIEN_SU_MUI':
        return QuestionSection.odor;
      case 'ORAL_SIGNS':
      case 'THUC_THE':
      case 'DAU_HIEU_KHOANG_MIENG':
        return QuestionSection.oralSigns;
      default:
        return QuestionSection.systemic;
    }
  }

  static double _parseSafeDouble(String? value, double fallback) {
    if (value == null) return fallback;
    return double.tryParse(value.trim()) ?? fallback;
  }

  static int _parseSafeInt(String? value, int fallback) {
    if (value == null) return fallback;
    return int.tryParse(value.trim()) ?? fallback;
  }

  static bool _parseSafeBool(String? value) {
    if (value == null) return false;
    final lower = value.trim().toLowerCase();
    return lower == 'true' || lower == '1' || lower == 'yes' || lower == 'có';
  }

  /// Tách mảng JSON [ { ... }, { ... } ] thành danh sách các chuỗi Object { ... }
  static List<String> splitJsonArrayObjects(String jsonArrayStr) {
    final list = <String>[];
    final text = jsonArrayStr.trim();
    if (!text.startsWith('[') || !text.endsWith(']')) return list;

    var depth = 0;
    var inQuotes = false;
    var escape = false;
    var objectStart = -1;

    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);

      if (escape) {
        escape = false;
        continue;
      }

      if (c == 0x5C) {
        // '\'
        escape = true;
        continue;
      }

      if (c == 0x22) {
        // '"'
        inQuotes = !inQuotes;
        continue;
      }

      if (!inQuotes) {
        if (c == 0x7B) {
          // '{'
          if (depth == 0) {
            objectStart = i;
          }
          depth++;
        } else if (c == 0x7D) {
          // '}'
          depth--;
          if (depth == 0 && objectStart != -1) {
            list.add(text.substring(objectStart, i + 1));
            objectStart = -1;
          }
        }
      }
    }

    return list;
  }

  /// Parse 1 chuỗi JSON Object `{ "key": "value" }` thành `Map<String, String>`
  static Map<String, String> parseJsonObjectSimple(String objectStr) {
    final map = <String, String>{};
    final text = objectStr.trim();
    if (!text.startsWith('{') || !text.endsWith('}')) return map;

    final inner = text.substring(1, text.length - 1).trim();
    var i = 0;
    final len = inner.length;

    bool isWs(int cu) =>
        cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D;

    while (i < len) {
      while (i < len && (isWs(inner.codeUnitAt(i)) || inner.codeUnitAt(i) == 0x2C)) {
        i++;
      }
      if (i >= len) break;

      if (inner.codeUnitAt(i) != 0x22) {
        i++;
        continue;
      }
      i++; // Bỏ dấu "
      final keyStart = i;
      while (i < len && inner.codeUnitAt(i) != 0x22) {
        if (inner.codeUnitAt(i) == 0x5C && i + 1 < len) i++;
        i++;
      }
      final key = inner.substring(keyStart, i);
      if (i < len) i++; // Bỏ dấu " đóng key

      while (i < len && (isWs(inner.codeUnitAt(i)) || inner.codeUnitAt(i) == 0x3A)) {
        i++;
      }
      if (i >= len) break;

      final valStartChar = inner.codeUnitAt(i);
      String value;

      if (valStartChar == 0x22) {
        // '"'
        i++;
        final strStart = i;
        while (i < len) {
          if (inner.codeUnitAt(i) == 0x5C && i + 1 < len) {
            i += 2;
            continue;
          }
          if (inner.codeUnitAt(i) == 0x22) break;
          i++;
        }
        value = inner.substring(strStart, i);
        if (i < len) i++;
      } else if (valStartChar == 0x5B || valStartChar == 0x7B) {
        // '[' or '{'
        final openChar = valStartChar;
        final closeChar = openChar == 0x5B ? 0x5D : 0x7D;
        final blockStart = i;
        var blockDepth = 0;
        var blockInQuotes = false;
        var blockEscape = false;

        while (i < len) {
          final bc = inner.codeUnitAt(i);
          if (blockEscape) {
            blockEscape = false;
            i++;
            continue;
          }
          if (bc == 0x5C) {
            blockEscape = true;
            i++;
            continue;
          }
          if (bc == 0x22) blockInQuotes = !blockInQuotes;

          if (!blockInQuotes) {
            if (bc == openChar) {
              blockDepth++;
            } else if (bc == closeChar) {
              blockDepth--;
              if (blockDepth == 0) {
                i++;
                break;
              }
            }
          }
          i++;
        }
        value = inner.substring(blockStart, i);
      } else {
        final primStart = i;
        while (i < len &&
            inner.codeUnitAt(i) != 0x2C &&
            inner.codeUnitAt(i) != 0x7D &&
            !isWs(inner.codeUnitAt(i))) {
          i++;
        }
        value = inner.substring(primStart, i).trim();
      }

      map[key] = value;
    }

    return map;
  }
}
