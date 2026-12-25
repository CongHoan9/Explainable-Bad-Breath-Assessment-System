import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../model/nguoi_duoc_danh_gia.dart';

import 'package:sqflite/sqflite.dart' as sqflite;

import '../../model/du_lieu_bang_hoi.dart';
import '../database/co_so_du_lieu.dart';
import '../database/luoc_do_du_lieu.dart';
import '../database/du_lieu_cham_soc.dart';
import '../database/ma_hoa_du_lieu_cuc_bo.dart';
import '../bang_hoi_va_trong_so.dart';
import 'du_lieu_lich_su.dart';

/// Giao diện Kho lưu trữ Lịch sử Đánh giá
abstract class IAssessmentHistoryRepository {
  bool saveAssessment(FullAssessmentResult result, {int? timestamp});
  List<AssessmentHistoryItem> getAllHistory();
  FullAssessmentResult? getAssessmentById(String id);
  bool deleteAssessment(String id);
  bool clearAllHistory();
  AssessmentProgressTrend calculateProgressTrend({
    List<AssessmentHistorySummary>? items,
  });
}

/// Lưu lịch sử vào SQLite, mã hóa chi tiết và giữ bản sao trong bộ nhớ.
class AssessmentHistoryRepository implements IAssessmentHistoryRepository {
  static final _instances = Expando<AssessmentHistoryRepository>();

  static AssessmentHistoryRepository get instance {
    final database = BreathCareDatabase.instance;
    return _instances[database] ??= AssessmentHistoryRepository.withDatabase(
      database,
    );
  }

  final BreathCareDatabase _dbHelper;

  /// Constructor cho kiểm thử độc lập với DB tùy chỉnh.
  AssessmentHistoryRepository.withDatabase(this._dbHelper);

  final List<AssessmentHistoryItem> _inMemoryCache = <AssessmentHistoryItem>[];
  final Map<String, String> _serializedPayloads = <String, String>{};
  bool _isHydratedFromDb = false;

  bool get isHydratedFromDb => _isHydratedFromDb;

  static bool save(FullAssessmentResult result, {int? timestamp}) =>
      instance.saveAssessment(result, timestamp: timestamp);

  static List<AssessmentHistoryItem> getAll() => instance.getAllHistory();

  static FullAssessmentResult? getById(String id) =>
      instance.getAssessmentById(id);

  static bool delete(String id) => instance.deleteAssessment(id);

  static bool clearAll() => instance.clearAllHistory();

  static AssessmentProgressTrend calculateTrend() =>
      instance.calculateProgressTrend();

  Future<QuestionnaireCycle> cycleFor(
    AssessmentPerson person, {
    DateTime? now,
  }) async =>
      QuestionnaireCycle.forPerson(person, await loadSummaries(), now: now);

  Future<List<Question>> questionsFor(
    AssessmentPerson person,
    QuestionnaireCycle cycle,
  ) async {
    final baseline = cycle.baseline;
    final followUp =
        cycle.previous != null && baseline?.person?.key == person.key;
    final answers = <String, Set<String>>{};
    if (followUp && baseline != null && _dbHelper.isOpen) {
      final db = await _dbHelper.database;
      final rows = await db.query(
        BreathCareSchema.tableAssessmentAnswers,
        columns: ['assessment_id', 'question_id', 'selected_option_ids'],
        where: "assessment_id = ? AND question_id IN ('BC_Q1','BC_Q2','BC_Q3','BC_Q14')",
        whereArgs: [baseline.id],
      );
      for (final row in rows) {
        final record = AssessmentAnswerRecord.fromRow(row);
        answers[record.questionId] = record.selectedOptionIds.toSet();
      }
    }
    return WeightedQuestionnaire.forPerson(
      followUp: followUp,
      gender: person.gender,
      baseline: answers,
    );
  }

  Future<AssessmentHistorySummary?> latestFor(AssessmentPerson person) async =>
      (await cycleFor(person)).latest;

  /// Chỉ đọc bản tóm tắt để lọc và so sánh mà không cần tải ảnh.
  Future<List<AssessmentHistorySummary>> loadSummaries() async {
    if (!_dbHelper.isOpen) return getAllHistory();
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableAssessments,
      columns: const [
        'id',
        'created_at',
        'severity_level',
        'severity_title',
        'avg_coverage_pct',
        'primary_cause',
        'wtci_total_score',
        'back_wtci_score',
        'recommended_specialty',
        'has_red_flag',
        'is_pseudo_halitosis',
        'next_recheck_at',
        'history_summary',
        'payload_mac',
      ],
      where: 'profile_id = ?',
      whereArgs: [BreathCareSchema.defaultProfileId],
      orderBy: 'created_at DESC, id DESC',
    );
    final summaries = <AssessmentHistorySummary>[];
    for (final row in rows) {
      final id = row['id'] as String;
      final compact = _dbHelper.cipher.decryptCompactOrNull(
        row['history_summary'] as String?,
      );
      AssessmentPerson? person;
      var hasPhoto = false;
      var isFollowUp = false;
      double? baselineCoverage;
      double? posteriorCoverage;
      final summary = compact == null
          ? null
          : jsonDecode(compact) as Map<String, dynamic>;
      // Bổ sung mã thân nhân và quan hệ cho bản ghi cũ để tránh gộp người trùng tên.
      if (summary != null && summary.containsKey('isFollowUp')) {
        person = AssessmentPerson.fromJson(summary['person']);
        hasPhoto = summary['hasPhoto'] == true;
        isFollowUp = summary['isFollowUp'] == true;
        baselineCoverage = (summary['baselineCoverage'] as num?)?.toDouble();
        posteriorCoverage = (summary['posteriorCoverage'] as num?)?.toDouble();
      } else {
        // Chỉ tạo chỉ mục cho bản ghi cũ một lần.
        Map<String, dynamic>? legacy;
        person = AssessmentPerson.fromJson(summary?['person']);
        hasPhoto = summary?['hasPhoto'] == true;
        try {
          legacy = await _loadMediaPayload(id);
          person = AssessmentPerson.fromJson(
            legacy?['person'] ?? summary?['person'],
          );
          hasPhoto =
              legacy?['analysisPhoto'] is String ||
              summary?['hasPhoto'] == true;
        } on FormatException {
          // Vẫn hiển thị được điểm khi không đọc được phần chi tiết.
        }
        if (legacy != null) {
          final result = _deserializeResult(legacy);
          isFollowUp = result?.isFollowUp ?? false;
          baselineCoverage = result?.baselinePosteriorCoverage;
          posteriorCoverage =
              result?.tongueSegmentation?.posteriorCoveragePercent;
          await db.update(
            BreathCareSchema.tableAssessments,
            {'history_summary': _encodeSummary(person, hasPhoto, result)},
            where: 'id = ? AND payload_mac = ?',
            whereArgs: [id, row['payload_mac']],
          );
        }
      }
      summaries.add(
        AssessmentHistorySummary(
          person: person,
          hasAnalysisPhoto: hasPhoto,
          isFollowUp: isFollowUp,
          baselinePosteriorCoverage: baselineCoverage,
          posteriorCoverage: posteriorCoverage,
          id: id,
          timestamp: row['created_at'] as int,
          severityLevel: row['severity_level'] as int,
          severityTitle: row['severity_title'] as String,
          averageCoveragePercentage: (row['avg_coverage_pct'] as num)
              .toDouble(),
          primaryCause: row['primary_cause'] as String,
          wtciTotalScore: row['wtci_total_score'] as int,
          backWtciScore: row['back_wtci_score'] as int,
          recommendedSpecialty: row['recommended_specialty'] as String,
          hasRedFlag: row['has_red_flag'] == 1,
          isPseudoHalitosis: row['is_pseudo_halitosis'] == 1,
          nextRecheckAt: row['next_recheck_at'] as int?,
        ),
      );
    }
    return summaries;
  }

  String _encodeSummary(
    AssessmentPerson? person,
    bool hasPhoto, [
    FullAssessmentResult? result,
  ]) => _dbHelper.cipher.encryptCompact(
    jsonEncode({
      'person': person == null
          ? null
          : {
              'name': person.name,
              'ageGroup': person.ageGroup,
              'gender': person.gender,
              'isSelf': person.isSelf,
              'familyMemberId': person.familyMemberId,
              'relationship': person.relationship,
              'confirmedAt': person.confirmedAt,
            },
      'hasPhoto': hasPhoto,
      'isFollowUp': result?.isFollowUp ?? false,
      'baselineCoverage': result?.baselinePosteriorCoverage,
      'posteriorCoverage': result?.tongueSegmentation?.posteriorCoveragePercent,
    }),
  );

  Future<({AssessmentHistoryItem item, AssessmentMedia? media})?> loadEntry(
    String id,
  ) async {
    if (!_dbHelper.isOpen) {
      final item = _inMemoryCache.where((item) => item.id == id).firstOrNull;
      return item == null ? null : (item: item, media: null);
    }
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableAssessments,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final decoded = _tryDecodePayload(rows.single);
    final item = await _hydrateAssessmentRow(db, rows.single, decoded);
    AssessmentMedia? media;
    try {
      media = _decodeMedia(decoded);
    } on FormatException {
      // Ảnh lỗi không cản việc xem kết quả đã lưu.
    }
    return (item: item, media: media);
  }

  /// Khởi tạo và nạp toàn bộ lịch sử từ SQLite lên bộ nhớ đệm.
  Future<List<AssessmentHistoryItem>> initialize() async {
    await _dbHelper.database;
    return reloadFromDatabase();
  }

  /// Đọc lại toàn bộ danh sách đánh giá từ SQLite và giải mã payload.
  Future<List<AssessmentHistoryItem>> reloadFromDatabase({
    String profileId = BreathCareSchema.defaultProfileId,
  }) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableAssessments,
      where: 'profile_id = ?',
      whereArgs: <Object?>[profileId],
      orderBy: 'created_at DESC',
    );

    final loaded = <AssessmentHistoryItem>[];
    for (final row in rows) {
      loaded.add(await _hydrateAssessmentRow(db, row, _tryDecodePayload(row)));
    }

    _inMemoryCache
      ..clear()
      ..addAll(loaded);
    _serializedPayloads.clear();
    for (final item in loaded) {
      _serializedPayloads[item.id] = serializeResult(item.fullResult);
    }
    _isHydratedFromDb = true;
    return List<AssessmentHistoryItem>.from(_inMemoryCache);
  }

  /// Lưu ảnh, điểm, sáu vùng và câu trả lời trong cùng một giao dịch.
  Future<AssessmentHistoryItem> saveAssessmentAsync(
    FullAssessmentResult result, {
    int? timestamp,
    Map<String, Set<String>> answers = const <String, Set<String>>{},
    Map<String, String> details = const <String, String>{},
    List<Question> questions = const <Question>[],
    String profileId = BreathCareSchema.defaultProfileId,
    String? imagePath,
    AssessmentPerson? person,
    AssessmentMedia? media,
  }) async {
    final item = _buildHistoryItem(
      result,
      timestamp: timestamp,
      person: person,
      hasAnalysisPhoto: media != null,
    );

    final db = await _dbHelper.database;
    await _ensureProfileExists(db, profileId);

    final payload = jsonDecode(serializeResult(result)) as Map<String, dynamic>;
    payload['person'] = person?.toJson();
    if (media != null) {
      payload['analysisPhoto'] = base64Encode(media.photoPng);
      payload['coatingOverlay'] = media.overlayPng == null
          ? null
          : base64Encode(media.overlayPng!);
    }
    final payloadJson = jsonEncode(payload);
    final encryptedPayload = _dbHelper.cipher.encryptString(payloadJson);
    final thumbnail = media == null
        ? null
        : await _makeThumbnail(media.photoPng);

    var wtciTotal = 0;
    var backWtci = 0;
    var frontWtci = 0;
    for (final r in result.tongueRegions) {
      wtciTotal += r.coatingThicknessLevel;
      if (r.isBackRegion) {
        backWtci += r.coatingThicknessLevel;
      } else {
        frontWtci += r.coatingThicknessLevel;
      }
    }

    var causeTongue = 0;
    var causeDentalGum = 0;
    var causeExtraOral = 0;
    for (final c in result.causeAnalysis) {
      final group = _classifyCauseGroup(c);
      if (group == 'TONGUE_COATING') causeTongue = 1;
      if (group == 'DENTAL_GUM') causeDentalGum = 1;
      if (group == 'EXTRA_ORAL') causeExtraOral = 1;
    }

    final nextRecheckAt =
        item.nextRecheckAt ??
        (item.timestamp +
            Duration(days: result.nextRecheckDays.clamp(1, 30)).inMilliseconds);

    await db.transaction((txn) async {
      // 1. Bảng chính `assessments` (UPDATE-first để giữ nguyên liên kết FK trong `care_reminders`)
      final assessmentRow = <String, Object?>{
        'id': result.id,
        'profile_id': profileId,
        'created_at': item.timestamp,
        'severity_level': result.severityLevel.clamp(0, 3),
        'severity_title': result.severityTitle,
        'wtci_total_score': wtciTotal,
        'back_wtci_score': backWtci,
        'front_wtci_score': frontWtci,
        'avg_coverage_pct': item.averageCoveragePercentage,
        'total_coverage_pct': result.tongueSegmentation?.totalCoveragePercent,
        'coating_color': result.coatingColor,
        'cause_tongue_coating': causeTongue,
        'cause_dental_gum': causeDentalGum,
        'cause_extra_oral': causeExtraOral,
        'is_pseudo_halitosis': result.isPseudoHalitosis ? 1 : 0,
        'has_red_flag': result.hasRedFlag ? 1 : 0,
        'primary_cause': item.primaryCause,
        'oral_risk_score': result.oralRiskScore,
        'extra_oral_risk_score': result.extraOralRiskScore,
        'fkg_confidence': result.tongueSegmentation?.confidenceScore ?? 0.92,
        'recommended_specialty': result.recommendedSpecialty,
        'next_recheck_at': nextRecheckAt,
        'image_quality_passed': result.qualityCheck.isAcceptable ? 1 : 0,
        'sharpness_score': result.qualityCheck.sharpnessScore,
        'brightness_score': result.qualityCheck.brightnessScore,
        'image_path': imagePath,
        'encrypted_payload': encryptedPayload.ciphertextBase64,
        'payload_iv': encryptedPayload.ivBase64,
        'payload_mac': encryptedPayload.macBase64,
        'history_summary': _encodeSummary(person, media != null, result),
        'photo_thumbnail': thumbnail == null
            ? null
            : _dbHelper.cipher.encryptCompact(base64Encode(thumbnail)),
      };
      final updatedAssessment = await txn.update(
        BreathCareSchema.tableAssessments,
        assessmentRow,
        where: 'id = ?',
        whereArgs: <Object?>[result.id],
      );
      if (updatedAssessment == 0) {
        await txn.insert(BreathCareSchema.tableAssessments, assessmentRow);
      }

      // 2. Bảng 6 vùng lưỡi `assessment_tongue_regions`
      await txn.delete(
        BreathCareSchema.tableAssessmentTongueRegions,
        where: 'assessment_id = ?',
        whereArgs: <Object?>[result.id],
      );
      const codes = <String>['A', 'B', 'C', 'D', 'E', 'F'];
      for (var i = 0; i < result.tongueRegions.length; i++) {
        final r = result.tongueRegions[i];
        final safeIdx = r.regionIndex.clamp(0, 5);
        await txn.insert(
          BreathCareSchema.tableAssessmentTongueRegions,
          <String, Object?>{
            'assessment_id': result.id,
            'region_index': safeIdx,
            'region_code': codes[safeIdx],
            'region_name': r.regionName,
            'is_back_region': r.isBackRegion ? 1 : 0,
            'thickness_level': r.coatingThicknessLevel.clamp(0, 3),
            'coverage_pct': r.coatingCoveragePercentage,
            'coating_color': result.coatingColor,
          },
          conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
        );
      }

      // 3. Bảng nguyên nhân `assessment_causes`
      await txn.delete(
        BreathCareSchema.tableAssessmentCauses,
        where: 'assessment_id = ?',
        whereArgs: <Object?>[result.id],
      );
      for (final c in result.causeAnalysis) {
        await txn.insert(
          BreathCareSchema.tableAssessmentCauses,
          <String, Object?>{
            'assessment_id': result.id,
            'cause_group': _classifyCauseGroup(c),
            'cause_name': c.causeName,
            'category': c.category,
            'contribution_pct': c.contributionPercent,
            'description': c.description,
          },
        );
      }

      // 4. Bảng đáp án bộ câu hỏi `assessment_answers`
      if (answers.isNotEmpty) {
        await txn.delete(
          BreathCareSchema.tableAssessmentAnswers,
          where: 'assessment_id = ?',
          whereArgs: <Object?>[result.id],
        );
        final questionById = <String, Question>{
          for (final q in questions) q.id: q,
        };
        final points =
            result.consultationBranch.isNotEmpty && !result.isFollowUp
            ? WeightedQuestionnaire.points(answers)
            : const <String, double>{};
        for (final entry in answers.entries) {
          final qId = entry.key;
          final selectedIds = entry.value.toList()..sort();
          final q = questionById[qId];
          final tags = <String>[];
          var score = 0.0;
          if (q != null) {
            for (final opt in q.luachon) {
              if (entry.value.contains(opt.id)) {
                if (opt.clinicalTag.isNotEmpty) tags.add(opt.clinicalTag);
                score += opt.trongso * q.trongso;
              }
            }
          }
          final detailRaw = (details[qId] ?? '').trim();
          final encryptedDetail = detailRaw.isNotEmpty
              ? _dbHelper.cipher.encryptCompact(detailRaw)
              : null;

          final answerRecord = AssessmentAnswerRecord(
            assessmentId: result.id,
            questionId: qId,
            sectionCode: q?.nhom.code ?? 'SYSTEMIC',
            selectedOptionIds: selectedIds,
            clinicalTags: tags,
            detailText: detailRaw,
            questionWeight: q?.trongso ?? 1.0,
            computedScore: points[qId] ?? score,
          );
          await txn.insert(
            BreathCareSchema.tableAssessmentAnswers,
            answerRecord.toRow(encryptedDetailText: encryptedDetail),
            conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
          );
        }
      }
    });

    _upsertCache(item);
    try {
      await _dbHelper.recordAuditEvent(
        'ASSESSMENT_SAVED',
        details:
            'Lưu phiên ${result.id} (severity=${result.severityLevel}, wtci=$wtciTotal, specialty=${result.recommendedSpecialty}).',
      );
    } catch (_) {
      // Kết quả đã được ghi vào cơ sở dữ liệu trước bước này.
    }

    return item;
  }

  Future<Map<String, dynamic>?> _loadMediaPayload(String id) async {
    if (!_dbHelper.isOpen) return null;
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableAssessments,
      columns: ['encrypted_payload', 'payload_iv', 'payload_mac'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _decodePayload(rows.single);
  }

  Map<String, dynamic> _decodePayload(Map<String, Object?> row) => jsonDecode(
    _dbHelper.cipher.decryptField(
      EncryptedField(
        ciphertextBase64: row['encrypted_payload'] as String,
        ivBase64: row['payload_iv'] as String,
        macBase64: row['payload_mac'] as String,
      ),
    ),
  ) as Map<String, dynamic>;

  Map<String, dynamic>? _tryDecodePayload(Map<String, Object?> row) {
    try {
      return _decodePayload(row);
    } on FormatException {
      return null;
    }
  }

  Future<Uint8List?> loadThumbnail(String id) async {
    if (!_dbHelper.isOpen) return null;
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableAssessments,
      columns: ['photo_thumbnail', 'payload_mac'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final encoded = _dbHelper.cipher.decryptCompactOrNull(
      row['photo_thumbnail'] as String?,
    );
    if (encoded != null) return base64Decode(encoded);

    final decoded = await _loadMediaPayload(id);
    final photo = decoded?['analysisPhoto'];
    if (photo is! String) return null;
    final thumbnail = await _makeThumbnail(base64Decode(photo));
    if (thumbnail != null) {
      await db.update(
        BreathCareSchema.tableAssessments,
        {
          'photo_thumbnail': _dbHelper.cipher.encryptCompact(
            base64Encode(thumbnail),
          ),
        },
        where: 'id = ? AND payload_mac = ?',
        whereArgs: [id, row['payload_mac']],
      );
    }
    return thumbnail;
  }

  Future<Uint8List?> _makeThumbnail(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodecWithSize(
        await ui.ImmutableBuffer.fromUint8List(bytes),
        getTargetSize: (width, height) {
          const limit = 192;
          if (math.max(width, height) <= limit) {
            return const ui.TargetImageSize();
          }
          return width >= height
              ? const ui.TargetImageSize(width: limit)
              : const ui.TargetImageSize(height: limit);
        },
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          return data?.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      // Vẫn lưu kết quả nếu không tạo được ảnh thu nhỏ.
      return null;
    }
  }

  Future<AssessmentMedia?> loadMedia(String id) async =>
      _decodeMedia(await _loadMediaPayload(id));

  static AssessmentMedia? _decodeMedia(Map<String, dynamic>? decoded) {
    final photo = decoded?['analysisPhoto'];
    if (photo is! String) return null;
    final overlay = decoded?['coatingOverlay'];
    Uint8List? overlayPng;
    if (overlay is String) {
      try {
        overlayPng = base64Decode(overlay);
      } on FormatException {
        // Vẫn xem được ảnh gốc nếu lớp phủ bị lỗi.
      }
    }
    return AssessmentMedia(
      photoPng: base64Decode(photo),
      overlayPng: overlayPng,
    );
  }

  /// Truy vấn chi tiết các câu trả lời đã lưu trong SQLite của một phiên đánh giá.
  Future<List<AssessmentAnswerRecord>> getAnswersForAssessment(
    String assessmentId,
  ) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableAssessmentAnswers,
      where: 'assessment_id = ?',
      whereArgs: <Object?>[assessmentId],
      orderBy: 'id ASC',
    );
    return rows.map((row) {
      final decryptedDetail =
          _dbHelper.cipher.decryptCompactOrNull(
            row['encrypted_detail_text'] as String?,
          ) ??
          '';
      return AssessmentAnswerRecord.fromRow(
        row,
        decryptedDetail: decryptedDetail,
      );
    }).toList();
  }

  /// So sánh biến thiên độ phủ và độ dày rêu theo từng vùng giải phẫu A–F giữa lần đầu và lần gần nhất.
  Future<List<RegionProgressDelta>> getRegionProgressDeltas({
    String profileId = BreathCareSchema.defaultProfileId,
  }) async {
    final history = _isHydratedFromDb
        ? getAllHistory()
        : await reloadFromDatabase(profileId: profileId);
    if (history.length < 2) return const <RegionProgressDelta>[];

    final oldest = history.last.fullResult.tongueRegions;
    final latest = history.first.fullResult.tongueRegions;
    final count = math.min(oldest.length, latest.length);
    final deltas = <RegionProgressDelta>[];
    for (var i = 0; i < count; i++) {
      deltas.add(
        RegionProgressDelta(
          regionIndex: latest[i].regionIndex,
          regionName: latest[i].regionName,
          isBackRegion: latest[i].isBackRegion,
          baselineCoveragePct: oldest[i].coatingCoveragePercentage,
          latestCoveragePct: latest[i].coatingCoveragePercentage,
          baselineThicknessLevel: oldest[i].coatingThicknessLevel,
          latestThicknessLevel: latest[i].coatingThicknessLevel,
        ),
      );
    }
    return deltas;
  }

  /// Xóa một phiên đánh giá (cascade xóa vùng lưỡi, nguyên nhân và câu trả lời).
  Future<bool> deleteAssessmentAsync(String id) async {
    _inMemoryCache.removeWhere((e) => e.id == id);
    _serializedPayloads.remove(id);
    if (!_dbHelper.isOpen) return true;
    final db = await _dbHelper.database;
    await db.delete(
      BreathCareSchema.tableAssessments,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    await _dbHelper.recordAuditEvent(
      'ASSESSMENT_DELETED',
      details: 'Đã xóa phiên đánh giá $id.',
    );
    return true;
  }

  /// Mặc định giữ hồ sơ và lịch nhắc, chỉ đặt lại khi bật wipeAllPersonalData.
  Future<bool> clearAllHistoryAsync({bool wipeAllPersonalData = false}) async {
    _inMemoryCache.clear();
    _serializedPayloads.clear();
    if (!_dbHelper.isOpen) return true;
    if (wipeAllPersonalData) {
      await _dbHelper.secureWipeAllData(reseedDefaults: true);
    } else {
      final db = await _dbHelper.database;
      await db.transaction((txn) async {
        await txn.delete(BreathCareSchema.tableAssessmentAnswers);
        await txn.delete(BreathCareSchema.tableAssessmentCauses);
        await txn.delete(BreathCareSchema.tableAssessmentTongueRegions);
        await txn.delete(BreathCareSchema.tableAssessments);
      });
      await _dbHelper.recordAuditEvent(
        'HISTORY_CLEARED',
        details: 'Đã xóa toàn bộ lịch sử đánh giá trên thiết bị.',
      );
    }
    return true;
  }

  // -------------------------------------------------------------------------
  // Triển khai API đồng bộ (giữ nguyên tương thích 100% với luồng & tests cũ)
  // -------------------------------------------------------------------------

  @override
  bool saveAssessment(FullAssessmentResult result, {int? timestamp}) {
    final item = _buildHistoryItem(result, timestamp: timestamp);
    _upsertCache(item);
    if (_dbHelper.isOpen) {
      unawaited(saveAssessmentAsync(result, timestamp: item.timestamp));
    }
    return true;
  }

  @override
  List<AssessmentHistoryItem> getAllHistory() {
    final copy = List<AssessmentHistoryItem>.from(_inMemoryCache);
    copy.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return copy;
  }

  @override
  FullAssessmentResult? getAssessmentById(String id) {
    for (final item in _inMemoryCache) {
      if (item.id == id) return item.fullResult;
    }
    final payload = _serializedPayloads[id];
    if (payload != null) {
      return deserializeResult(payload);
    }
    return null;
  }

  @override
  bool deleteAssessment(String id) {
    _inMemoryCache.removeWhere((e) => e.id == id);
    _serializedPayloads.remove(id);
    if (_dbHelper.isOpen) {
      unawaited(deleteAssessmentAsync(id));
    }
    return true;
  }

  @override
  bool clearAllHistory() {
    _inMemoryCache.clear();
    _serializedPayloads.clear();
    if (_dbHelper.isOpen) {
      unawaited(clearAllHistoryAsync(wipeAllPersonalData: false));
    }
    return true;
  }

  @override
  AssessmentProgressTrend calculateProgressTrend({
    List<AssessmentHistorySummary>? items,
  }) {
    final history = items == null
        ? getAllHistory()
        : (List<AssessmentHistorySummary>.from(items)
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp)));
    if (history.isEmpty) {
      return const AssessmentProgressTrend(
        summaryMessage: 'Chưa có dữ liệu lịch sử để theo dõi tiến triển.',
        clinicalGuidance: 'Hãy thực hiện lần đánh giá đầu tiên để bắt đầu theo dõi sức khỏe khoang miệng.',
      );
    }

    if (history.length == 1 && history.first.isFollowUp) {
      final visit = history.first;
      return AssessmentProgressTrend(
        totalAssessments: 1,
        baselineCoveragePercentage: visit.averageCoveragePercentage,
        currentCoveragePercentage: visit.averageCoveragePercentage,
        summaryMessage: visit.severityTitle,
        clinicalGuidance: 'Xem lại tư vấn của lần theo dõi gần nhất.',
      );
    }
    if (history.length == 1) {
      final single = history.first;
      final nextDays = single is AssessmentHistoryItem
          ? single.fullResult.nextRecheckDays
          : single.nextRecheckAt == null
          ? 7
          : Duration(milliseconds: single.nextRecheckAt! - single.timestamp)
                .inDays;
      return AssessmentProgressTrend(
        totalAssessments: 1,
        baselineSeverityLevel: single.severityLevel,
        currentSeverityLevel: single.severityLevel,
        baselineCoveragePercentage: single.averageCoveragePercentage,
        currentCoveragePercentage: single.averageCoveragePercentage,
        baselineWtciScore: single.wtciTotalScore,
        currentWtciScore: single.wtciTotalScore,
        isImproving: false,
        coverageReductionPercentage: 0.0,
        summaryMessage:
            'Bạn đã hoàn thành lần đánh giá ban đầu: ${single.severityTitle}.',
        clinicalGuidance:
            'Duy trì chải lưỡi 2 lần mỗi ngày và kiểm tra lại sau $nextDays ngày để đánh giá mức độ cải thiện.',
      );
    }

    final oldest = history.last;
    final newest = history.first;

    final coverageDelta =
        oldest.averageCoveragePercentage - newest.averageCoveragePercentage;
    if (oldest.isFollowUp || newest.isFollowUp) {
      return AssessmentProgressTrend(
        totalAssessments: history.length,
        baselineCoveragePercentage: oldest.averageCoveragePercentage,
        currentCoveragePercentage: newest.averageCoveragePercentage,
        baselineWtciScore: oldest.wtciTotalScore,
        currentWtciScore: newest.wtciTotalScore,
        isImproving: coverageDelta > 5,
        summaryMessage:
            'Độ phủ rêu trung bình từ ${oldest.averageCoveragePercentage.toStringAsFixed(1)}% đến ${newest.averageCoveragePercentage.toStringAsFixed(1)}%.',
        clinicalGuidance:
            'Xem lại ảnh và phản hồi từng lần để theo dõi tiến triển.',
      );
    }
    final severityDelta = oldest.severityLevel - newest.severityLevel;
    final wtciDelta = oldest.wtciTotalScore - newest.wtciTotalScore;
    final isImproving =
        severityDelta > 0 || coverageDelta > 5.0 || wtciDelta >= 2;

    final String summary;
    if (isImproving) {
      if (severityDelta > 0) {
        summary =
            'Tiến triển tích cực: Mức độ hơi thở đã giảm từ ${oldest.severityTitle} xuống ${newest.severityTitle}.';
      } else {
        summary =
            'Tiến triển tốt: Tỷ lệ mảng rêu cuống lưỡi đã giảm ${coverageDelta.toStringAsFixed(1)}% so với lần khám ban đầu.';
      }
    } else if (newest.severityLevel == 0) {
      summary = 'Sức khỏe hơi thở duy trì ở mức tối ưu: Bình thường, không có dấu hiệu tích tụ rêu vi khuẩn.';
    } else {
      summary = 'Tình trạng ổn định. Hãy kiên trì tăng thời gian chải răng (2–3 phút) và chải sâu vùng cuống lưỡi kết hợp chỉ nha khoa.';
    }

    final guidance = newest.severityLevel >= 2
        ? 'Mức độ tích tụ còn đáng kể, nên đặt lịch khám chuyên khoa Răng Hàm Mặt để được cạo vôi răng chuyên sâu.'
        : 'Tiếp tục thói quen vệ sinh đúng cách, uống đủ 2 lít nước mỗi ngày và hạn chế ăn đêm.';

    return AssessmentProgressTrend(
      totalAssessments: history.length,
      baselineSeverityLevel: oldest.severityLevel,
      currentSeverityLevel: newest.severityLevel,
      baselineCoveragePercentage: oldest.averageCoveragePercentage,
      currentCoveragePercentage: newest.averageCoveragePercentage,
      baselineWtciScore: oldest.wtciTotalScore,
      currentWtciScore: newest.wtciTotalScore,
      isImproving: isImproving,
      coverageReductionPercentage: math.max(0.0, coverageDelta),
      summaryMessage: summary,
      clinicalGuidance: guidance,
    );
  }

  // -------------------------------------------------------------------------
  // Helpers nội bộ & Serialization JSON chuẩn `dart:convert`
  // -------------------------------------------------------------------------

  Future<void> _ensureProfileExists(
    sqflite.Database db,
    String profileId,
  ) async {
    final rows = await db.query(
      BreathCareSchema.tableUserProfiles,
      columns: const <String>['id'],
      where: 'id = ?',
      whereArgs: <Object?>[profileId],
      limit: 1,
    );
    if (rows.isEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.insert(
        BreathCareSchema.tableUserProfiles,
        UserProfileRecord(
          id: profileId,
          pseudonymCode: LocalPayloadCipher.generatePseudonymCode(),
          createdAt: now,
          updatedAt: now,
          consentUpdatedAt: now,
        ).toRow(),
        conflictAlgorithm: sqflite.ConflictAlgorithm.ignore,
      );
    }
  }

  Future<AssessmentHistoryItem> _hydrateAssessmentRow(
    sqflite.Database db,
    Map<String, Object?> row,
    Map<String, dynamic>? decoded,
  ) async {
    final id = row['id'] as String;
    final createdAt = (row['created_at'] as int?) ?? 0;
    final severityLevel = (row['severity_level'] as int?) ?? 0;
    final severityTitle = (row['severity_title'] as String?) ?? '';
    final avgCoverage = ((row['avg_coverage_pct'] as num?) ?? 0.0).toDouble();
    final primaryCause =
        (row['primary_cause'] as String?) ?? 'Rêu lưỡi cuống lưỡi';
    final wtciTotal = (row['wtci_total_score'] as int?) ?? 0;
    final backWtci = (row['back_wtci_score'] as int?) ?? 0;
    final specialty = (row['recommended_specialty'] as String?) ?? 'SELF_CARE';
    final hasRedFlag = ((row['has_red_flag'] as int?) ?? 0) == 1;
    final isPseudo = ((row['is_pseudo_halitosis'] as int?) ?? 0) == 1;
    final nextRecheckAt = row['next_recheck_at'] as int?;

    FullAssessmentResult? fullResult;
    AssessmentPerson? person;
    final hasAnalysisPhoto = decoded?['analysisPhoto'] is String;
    try {
      person = AssessmentPerson.fromJson(decoded?['person']);
      if (decoded != null) fullResult = _deserializeResult(decoded);
    } catch (_) {
      fullResult = null;
    }

    // Nếu payload không giải mã được (vd đổi khóa), tái dựng từ các bảng chuẩn hóa
    if (fullResult == null) {
      final regionRows = await db.query(
        BreathCareSchema.tableAssessmentTongueRegions,
        where: 'assessment_id = ?',
        whereArgs: <Object?>[id],
        orderBy: 'region_index ASC',
      );
      final regions = regionRows
          .map(
            (r) => TongueRegionWTCI(
              regionIndex: (r['region_index'] as int?) ?? 0,
              regionName: (r['region_name'] as String?) ?? '',
              isBackRegion: ((r['is_back_region'] as int?) ?? 0) == 1,
              coatingThicknessLevel: (r['thickness_level'] as int?) ?? 0,
              coatingCoveragePercentage: ((r['coverage_pct'] as num?) ?? 0.0)
                  .toDouble(),
            ),
          )
          .toList();

      final causeRows = await db.query(
        BreathCareSchema.tableAssessmentCauses,
        where: 'assessment_id = ?',
        whereArgs: <Object?>[id],
      );
      final causes = causeRows
          .map(
            (c) => CauseContribution(
              causeName: (c['cause_name'] as String?) ?? '',
              category: (c['category'] as String?) ?? '',
              contributionPercent: (c['contribution_pct'] as int?) ?? 0,
              description: (c['description'] as String?) ?? '',
            ),
          )
          .toList();

      fullResult = FullAssessmentResult(
        id: id,
        severityLevel: severityLevel,
        severityTitle: severityTitle,
        tongueRegions: regions,
        causeAnalysis: causes,
        recommendedSpecialty: specialty,
        hasRedFlag: hasRedFlag,
        isPseudoHalitosis: isPseudo,
        coatingColor: (row['coating_color'] as String?) ?? 'white',
        oralRiskScore: ((row['oral_risk_score'] as num?) ?? 0.0).toDouble(),
        extraOralRiskScore: ((row['extra_oral_risk_score'] as num?) ?? 0.0)
            .toDouble(),
      );
    }

    return AssessmentHistoryItem(
      person: person,
      hasAnalysisPhoto: hasAnalysisPhoto,
      id: id,
      timestamp: createdAt,
      severityLevel: severityLevel,
      severityTitle: severityTitle,
      averageCoveragePercentage: avgCoverage,
      primaryCause: primaryCause,
      fullResult: fullResult,
      isFollowUp: fullResult.isFollowUp,
      baselinePosteriorCoverage: fullResult.baselinePosteriorCoverage,
      posteriorCoverage:
          fullResult.tongueSegmentation?.posteriorCoveragePercent,
      wtciTotalScore: wtciTotal,
      backWtciScore: backWtci,
      recommendedSpecialty: specialty,
      hasRedFlag: hasRedFlag,
      isPseudoHalitosis: isPseudo,
      nextRecheckAt: nextRecheckAt,
    );
  }

  AssessmentHistoryItem _buildHistoryItem(
    FullAssessmentResult result, {
    int? timestamp,
    AssessmentPerson? person,
    bool hasAnalysisPhoto = false,
  }) {
    final ts = timestamp ?? DateTime.now().millisecondsSinceEpoch;
    var avgCoverage = 0.0;
    var wtciTotal = 0;
    var backWtci = 0;
    if (result.tongueRegions.isNotEmpty) {
      var sum = 0.0;
      for (final r in result.tongueRegions) {
        sum += r.coatingCoveragePercentage;
        wtciTotal += r.coatingThicknessLevel;
        if (r.isBackRegion) backWtci += r.coatingThicknessLevel;
      }
      // Lịch sử lấy trung bình sáu tỷ lệ, mỗi vùng có trọng số bằng nhau.
      avgCoverage = sum / result.tongueRegions.length;
    }

    var topCause = result.consultationBranch.isEmpty
        ? 'Rêu lưỡi cuống lưỡi'
        : result.consultationBranch;
    var maxPct = -1;
    for (final c in result.causeAnalysis) {
      if (c.contributionPercent > maxPct) {
        maxPct = c.contributionPercent;
        topCause = c.causeName;
      }
    }

    final nextRecheckAt =
        ts + Duration(days: result.nextRecheckDays.clamp(1, 30)).inMilliseconds;

    return AssessmentHistoryItem(
      person: person,
      hasAnalysisPhoto: hasAnalysisPhoto,
      id: result.id,
      timestamp: ts,
      severityLevel: result.severityLevel,
      severityTitle: result.severityTitle,
      averageCoveragePercentage: avgCoverage,
      primaryCause: topCause,
      fullResult: result,
      isFollowUp: result.isFollowUp,
      baselinePosteriorCoverage: result.baselinePosteriorCoverage,
      posteriorCoverage: result.tongueSegmentation?.posteriorCoveragePercent,
      wtciTotalScore: wtciTotal,
      backWtciScore: backWtci,
      recommendedSpecialty: result.recommendedSpecialty,
      hasRedFlag: result.hasRedFlag,
      isPseudoHalitosis: result.isPseudoHalitosis,
      nextRecheckAt: nextRecheckAt,
    );
  }

  void _upsertCache(AssessmentHistoryItem item) {
    _serializedPayloads[item.id] = serializeResult(item.fullResult);
    _inMemoryCache.removeWhere((e) => e.id == item.id);
    _inMemoryCache.insert(0, item);
  }

  static String _classifyCauseGroup(CauseContribution c) {
    final text = '${c.causeName} ${c.category}'.toLowerCase();
    if (text.contains('rêu') ||
        text.contains('wtci') ||
        text.contains('lưỡi')) {
      return 'TONGUE_COATING';
    }
    if (text.contains('nướu') ||
        text.contains('nha chu') ||
        text.contains('răng')) {
      return 'DENTAL_GUM';
    }
    if (text.contains('trào ngược') ||
        text.contains('tiêu hóa') ||
        text.contains('tai mũi họng') ||
        text.contains('hô hấp') ||
        text.contains('chuyển hóa')) {
      return 'EXTRA_ORAL';
    }
    return 'NORMAL';
  }

  static Map<String, Object?>? _encodeSegmentation(
    TongueSegmentationModelOutput? value,
  ) {
    if (value == null) return null;
    List<List<double>> points(List<NormalizedPoint> items) =>
        items.map((point) => [point.x, point.y]).toList();
    return {
      'contour': points(value.contourPoints),
      'gridFrame': points(value.gridFrame),
      'dividers': value.dividerPolylines.map(points).toList(),
      'centers': value.regionCentroids.map(
        (key, point) => MapEntry(key, [point.x, point.y]),
      ),
      'outlines': value.regionOutlines.map(
        (key, loops) => MapEntry(key.toString(), loops.map(points).toList()),
      ),
      'totalScore': value.totalScoreWTCI,
      'coverage': value.totalCoveragePercent,
      'posteriorCoverage': value.posteriorCoveragePercent,
      'confidence': value.confidenceScore,
      'experimental': value.isExperimentalModel,
      'coatingColorEstimate': value.coatingColorEstimate?.toJson(),
      if (value.tongueExpert != null)
        'tongueExpert': value.tongueExpert!.toJson(),
    };
  }

  static TongueSegmentationModelOutput? _decodeSegmentation(
    Object? value,
    List<TongueRegionWTCI> regions,
  ) {
    if (value is! Map) return null;
    List<NormalizedPoint> points(Object? data) => data is List
        ? data
              .map(
                (point) => NormalizedPoint(
                  (point[0] as num).toDouble(),
                  (point[1] as num).toDouble(),
                ),
              )
              .toList()
        : [];
    final centers = value['centers'];
    final outlines = value['outlines'];
    return TongueSegmentationModelOutput(
      regions: regions,
      contourPoints: points(value['contour']),
      gridFrame: points(value['gridFrame']),
      dividerPolylines: (value['dividers'] as List? ?? []).map(points).toList(),
      regionCentroids: centers is Map
          ? centers.map(
              (key, point) => MapEntry(
                key.toString(),
                NormalizedPoint(
                  (point[0] as num).toDouble(),
                  (point[1] as num).toDouble(),
                ),
              ),
            )
          : {},
      regionOutlines: outlines is Map
          ? outlines.map(
              (key, loops) => MapEntry(
                int.parse(key.toString()),
                (loops as List).map(points).toList(),
              ),
            )
          : {},
      totalScoreWTCI: (value['totalScore'] as num?)?.toInt() ?? 0,
      totalCoveragePercent: (value['coverage'] as num?)?.toDouble(),
      posteriorCoveragePercent: (value['posteriorCoverage'] as num?)
          ?.toDouble(),
      confidenceScore: (value['confidence'] as num?)?.toDouble() ?? 0,
      isExperimentalModel: value['experimental'] == true,
      coatingColorEstimate: TongueCoatingColor.fromJson(
        value['coatingColorEstimate'],
      ),
      tongueExpert: TonguExpertEstimate.fromJson(value['tongueExpert']),
    );
  }

  static String serializeResult(FullAssessmentResult result) {
    final map = <String, Object?>{
      'tongueSegmentation': _encodeSegmentation(result.tongueSegmentation),
      'id': result.id,
      'severityLevel': result.severityLevel,
      'severityTitle': result.severityTitle,
      'aiExplanation': result.aiExplanation,
      'personalizedRecommendation': result.personalizedRecommendation,
      'isPseudoHalitosis': result.isPseudoHalitosis,
      'hasRedFlag': result.hasRedFlag,
      'recommendedSpecialty': result.recommendedSpecialty,
      'coatingColor': result.coatingColor,
      'oralRiskScore': result.oralRiskScore,
      'extraOralRiskScore': result.extraOralRiskScore,
      'imageRiskScore': result.imageRiskScore,
      'usesWeightedQuestionnaire': result.usesWeightedQuestionnaire,
      'consultationIntro': result.consultationIntro,
      'consultationBranch': result.consultationBranch,
      'previousAssessmentId': result.previousAssessmentId,
      'baselinePosteriorCoverage': result.baselinePosteriorCoverage,
      'nextRecheckDays': result.nextRecheckDays,
      'treatmentAdviceSteps': result.treatmentAdviceSteps,
      'qualityCheck': <String, Object?>{
        'isSharp': result.qualityCheck.isSharp,
        'sharpnessScore': result.qualityCheck.sharpnessScore,
        'isLightingGood': result.qualityCheck.isLightingGood,
        'brightnessScore': result.qualityCheck.brightnessScore,
        'isAlignedProperly': result.qualityCheck.isAlignedProperly,
        'alignmentMessage': result.qualityCheck.alignmentMessage,
        'isStable': result.qualityCheck.isStable,
      },
      'tongueRegions': result.tongueRegions
          .map(
            (r) => <String, Object?>{
              'regionIndex': r.regionIndex,
              'regionName': r.regionName,
              'isBackRegion': r.isBackRegion,
              'coatingThicknessLevel': r.coatingThicknessLevel,
              'coatingCoveragePercentage': r.coatingCoveragePercentage,
              if (r.coatingThicknessEstimate != null)
                'coatingThicknessEstimate': r.coatingThicknessEstimate!.name,
            },
          )
          .toList(),
      'causeAnalysis': result.causeAnalysis
          .map(
            (c) => <String, Object?>{
              'causeName': c.causeName,
              'category': c.category,
              'contributionPercent': c.contributionPercent,
              'description': c.description,
            },
          )
          .toList(),
      'tongueBrushingGuide': <String, Object?>{
        'isLeftHanded': result.tongueBrushingGuide.isLeftHanded,
        'antiGagTechnique': result.tongueBrushingGuide.antiGagTechnique,
        'angleGuide': result.tongueBrushingGuide.angleGuide,
        'stepGuide': result.tongueBrushingGuide.stepGuide,
      },
    };
    return jsonEncode(map);
  }

  static FullAssessmentResult? deserializeResult(String jsonString) {
    try {
      final decoded = jsonDecode(jsonString);
      return decoded is Map<String, dynamic>
          ? _deserializeResult(decoded)
          : null;
    } on FormatException {
      return null;
    }
  }

  static FullAssessmentResult? _deserializeResult(
    Map<String, dynamic> decoded,
  ) {
    try {
      final regionsRaw = decoded['tongueRegions'];
      final regions = <TongueRegionWTCI>[];
      if (regionsRaw is List) {
        for (var idx = 0; idx < regionsRaw.length; idx++) {
          final r = regionsRaw[idx];
          if (r is Map) {
            regions.add(
              TongueRegionWTCI(
                regionIndex: (r['regionIndex'] as num?)?.toInt() ?? idx,
                regionName: (r['regionName'] as String?) ?? 'Vùng $idx',
                isBackRegion: (r['isBackRegion'] as bool?) ?? (idx < 3),
                coatingThicknessLevel:
                    (r['coatingThicknessLevel'] as num?)?.toInt() ?? 1,
                coatingCoveragePercentage:
                    (r['coatingCoveragePercentage'] as num?)?.toDouble() ??
                    30.0,
                coatingThicknessEstimate: CoatingThicknessEstimate.fromName(
                  r['coatingThicknessEstimate'],
                ),
              ),
            );
          }
        }
      }

      final causesRaw = decoded['causeAnalysis'];
      final causes = <CauseContribution>[];
      if (causesRaw is List) {
        for (final c in causesRaw) {
          if (c is Map) {
            causes.add(
              CauseContribution(
                causeName: (c['causeName'] as String?) ?? '',
                category: (c['category'] as String?) ?? 'Trong miệng',
                contributionPercent:
                    (c['contributionPercent'] as num?)?.toInt() ?? 50,
                description: (c['description'] as String?) ?? '',
              ),
            );
          }
        }
      }

      final gRaw = decoded['tongueBrushingGuide'];
      final TongueBrushingGuide guide;
      if (gRaw is Map) {
        final stepsRaw = gRaw['stepGuide'];
        final steps = stepsRaw is List
            ? stepsRaw.map((e) => e.toString()).toList()
            : const TongueBrushingGuide().stepGuide;
        guide = TongueBrushingGuide(
          isLeftHanded: (gRaw['isLeftHanded'] as bool?) ?? false,
          antiGagTechnique:
              (gRaw['antiGagTechnique'] as String?) ??
              const TongueBrushingGuide().antiGagTechnique,
          angleGuide:
              (gRaw['angleGuide'] as String?) ??
              const TongueBrushingGuide().angleGuide,
          stepGuide: steps,
        );
      } else {
        guide = const TongueBrushingGuide();
      }

      final qRaw = decoded['qualityCheck'];
      final CameraQualityAssessment qualityCheck;
      if (qRaw is Map) {
        qualityCheck = CameraQualityAssessment(
          isSharp: (qRaw['isSharp'] as bool?) ?? true,
          sharpnessScore: (qRaw['sharpnessScore'] as num?)?.toDouble() ?? 88.5,
          isLightingGood: (qRaw['isLightingGood'] as bool?) ?? true,
          brightnessScore:
              (qRaw['brightnessScore'] as num?)?.toDouble() ?? 142.0,
          isAlignedProperly: (qRaw['isAlignedProperly'] as bool?) ?? true,
          alignmentMessage:
              (qRaw['alignmentMessage'] as String?) ??
              'Lưỡi nằm đúng trọng tâm khung ngắm',
          isStable: (qRaw['isStable'] as bool?) ?? true,
        );
      } else {
        qualityCheck = const CameraQualityAssessment();
      }

      final adviceRaw = decoded['treatmentAdviceSteps'];
      final adviceSteps = adviceRaw is List
          ? adviceRaw.map((e) => e.toString()).toList()
          : const <String>[];

      return FullAssessmentResult(
        id: (decoded['id'] as String?) ?? 'BC-REC',
        severityLevel: (decoded['severityLevel'] as num?)?.toInt() ?? 1,
        severityTitle: (decoded['severityTitle'] as String?) ?? 'Mức độ nhẹ',
        qualityCheck: qualityCheck,
        tongueRegions: regions,
        tongueSegmentation: _decodeSegmentation(
          decoded['tongueSegmentation'],
          regions,
        ),
        causeAnalysis: causes,
        aiExplanation: (decoded['aiExplanation'] as String?) ?? '',
        personalizedRecommendation:
            (decoded['personalizedRecommendation'] as String?) ?? '',
        tongueBrushingGuide: guide,
        isPseudoHalitosis: (decoded['isPseudoHalitosis'] as bool?) ?? false,
        hasRedFlag: (decoded['hasRedFlag'] as bool?) ?? false,
        recommendedSpecialty:
            (decoded['recommendedSpecialty'] as String?) ?? 'SELF_CARE',
        coatingColor: (decoded['coatingColor'] as String?) ?? 'white',
        oralRiskScore: (decoded['oralRiskScore'] as num?)?.toDouble() ?? 0.0,
        extraOralRiskScore:
            (decoded['extraOralRiskScore'] as num?)?.toDouble() ?? 0.0,
        imageRiskScore: (decoded['imageRiskScore'] as num?)?.toDouble(),
        usesWeightedQuestionnaire: decoded['usesWeightedQuestionnaire'] == true,
        consultationIntro: decoded['consultationIntro'] as String? ?? '',
        consultationBranch: decoded['consultationBranch'] as String? ?? '',
        previousAssessmentId: decoded['previousAssessmentId'] as String?,
        baselinePosteriorCoverage:
            (decoded['baselinePosteriorCoverage'] as num?)?.toDouble(),
        nextRecheckDays: (decoded['nextRecheckDays'] as num?)?.toInt() ?? 7,
        treatmentAdviceSteps: adviceSteps,
      );
    } catch (_) {
      return null;
    }
  }
}
