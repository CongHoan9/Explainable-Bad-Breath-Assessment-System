import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'breath_care_schema.dart';
import 'care_tracking_models.dart';
import 'local_payload_cipher.dart';

/// =========================================================================
/// LÕI CƠ SỞ DỮ LIỆU SQLITE BREATHCARE AI (LOCAL ENCRYPTED SQLITE ENGINE)
/// =========================================================================
/// - Hỗ trợ đa nền tảng: Android/iOS (`sqflite`) và Desktop/Test (`sqflite_common_ffi`).
/// - Bật `PRAGMA foreign_keys = ON` và `PRAGMA secure_delete = ON` (ghi đè byte 0 khi xóa).
/// - Mã hóa xác thực (Encrypt-then-MAC) cho toàn bộ payload nhạy cảm lưu trữ tại chỗ.
/// - Ghi nhật ký kiểm toán cục bộ (`privacy_audit_logs`) & hỗ trợ xuất/xóa sạch dữ liệu.
class BreathCareDatabase {
  static BreathCareDatabase _instance = BreathCareDatabase._internal();
  static BreathCareDatabase get instance => _instance;

  static bool _ffiInitialized = false;

  sqflite.Database? _db;
  LocalPayloadCipher? _cipher;
  String? _dbPath;
  String? _keyDirectoryPath;
  bool _isInMemory = false;
  bool _retired = false;

  BreathCareDatabase._internal({
    this.accountStorageId,
    this._usesLegacyData = false,
    this._isGuest = false,
  });

  final String? accountStorageId;
  final bool _usesLegacyData;
  final bool _isGuest;

  bool get isOpen => _db != null && _db!.isOpen;
  String? get databasePath => _dbPath;
  bool get isInMemory => _isInMemory;

  LocalPayloadCipher get cipher {
    final c = _cipher;
    if (c == null) {
      throw StateError('BreathCareDatabase chưa được khởi tạo cipher.');
    }
    return c;
  }

  /// Thay thế instance toàn cục (hữu ích cho kiểm thử tích hợp với DB tạm / `:memory:`).
  static void setTestInstance(BreathCareDatabase db) {
    _instance = db;
  }

  static void resetSingleton() {
    _instance = BreathCareDatabase._internal();
  }

  /// Keep the original database with the one pre-existing password account.
  /// New accounts each get their own SQLite file, keys and export directory.
  static Future<void> selectAccount(
    String? storageId, {
    bool usesLegacyData = false,
    String? customDirectoryPath,
  }) async {
    if (storageId != null &&
        !RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(storageId)) {
      throw ArgumentError('Invalid account storage ID.');
    }
    final previous = _instance;
    if ((storageId == null && previous._isGuest) ||
        (storageId != null &&
            previous.isOpen &&
            previous.accountStorageId == storageId)) {
      return;
    }
    final next = BreathCareDatabase._internal(
      accountStorageId: storageId,
      usesLegacyData: usesLegacyData,
      isGuest: storageId == null,
    );
    if (storageId != null) {
      // Sqflite reuses open handles for the same on-disk path by default.
      if (usesLegacyData &&
          previous.accountStorageId == null &&
          previous.isOpen) {
        await previous.close();
      }
      await next.initialize(customDirectoryPath: customDirectoryPath);
    }
    _instance = next;
    previous._retired = true;
    await previous.close();
  }

  static void _ensurePlatformFactory() {
    if (kIsWeb) return;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      if (!_ffiInitialized) {
        sqfliteFfiInit();
        sqflite.databaseFactory = databaseFactoryFfi;
        _ffiInitialized = true;
      }
    }
  }

  /// Khởi tạo DB mặc định trong thư mục ứng dụng (an toàn khi gọi nhiều lần).
  Future<sqflite.Database> initialize({String? customDirectoryPath}) async {
    if (_retired || _isGuest) {
      throw StateError('No active account database.');
    }
    if (isOpen) return _db!;
    _ensurePlatformFactory();

    String baseDir;
    if (customDirectoryPath != null) {
      baseDir = customDirectoryPath;
    } else if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final dbDir = await sqflite.getDatabasesPath();
      baseDir = dbDir;
    } else {
      try {
        final supportDir = await getApplicationSupportDirectory();
        baseDir = p.join(supportDir.path, 'breathcare_db');
      } catch (_) {
        baseDir = p.join(Directory.systemTemp.path, 'breathcare_db');
      }
    }

    if (accountStorageId != null && !_usesLegacyData) {
      baseDir = p.join(baseDir, 'accounts', accountStorageId!);
    }
    await Directory(baseDir).create(recursive: true);
    final dbFilePath = p.join(baseDir, BreathCareSchema.databaseName);
    final keyDir = p.join(baseDir, 'keystore');
    final cipher = await LocalPayloadCipher.openOrCreateInDirectory(keyDir);

    return openAtPath(dbFilePath, cipher: cipher, keyDirectoryPath: keyDir);
  }

  /// Mở một CSDL SQLite tại đường dẫn chỉ định (hỗ trợ kiểm thử lưu bền vững).
  static Future<BreathCareDatabase> openAtPathStatic(
    String filePath, {
    LocalPayloadCipher? cipher,
    String? keyDirectoryPath,
  }) async {
    final instance = BreathCareDatabase._internal();
    await instance.openAtPath(
      filePath,
      cipher: cipher,
      keyDirectoryPath: keyDirectoryPath,
    );
    return instance;
  }

  /// Mở CSDL SQLite trong bộ nhớ (`:memory:`) chạy bằng engine SQLite thật cho unit test.
  static Future<BreathCareDatabase> openInMemory({
    LocalPayloadCipher? cipher,
  }) async {
    final instance = BreathCareDatabase._internal();
    _ensurePlatformFactory();
    instance._isInMemory = true;
    instance._dbPath = sqflite.inMemoryDatabasePath;
    instance._cipher = cipher ?? LocalPayloadCipher.ephemeral();
    instance._db = await databaseFactoryFfi.openDatabase(
      sqflite.inMemoryDatabasePath,
      options: sqflite.OpenDatabaseOptions(
        version: BreathCareSchema.databaseVersion,
        singleInstance: false,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
          await db.execute('PRAGMA secure_delete = ON;');
        },
        onCreate: (db, version) async {
          await _createSchemaAndSeed(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _runMigrations(db, oldVersion, newVersion);
        },
      ),
    );
    return instance;
  }

  Future<sqflite.Database> openAtPath(
    String filePath, {
    LocalPayloadCipher? cipher,
    String? keyDirectoryPath,
  }) async {
    if (isOpen) return _db!;
    _ensurePlatformFactory();

    _isInMemory = filePath == sqflite.inMemoryDatabasePath;
    _dbPath = filePath;
    _keyDirectoryPath = keyDirectoryPath;
    _cipher = cipher ?? LocalPayloadCipher.ephemeral();

    final factory =
        (!kIsWeb &&
            (Platform.isWindows || Platform.isLinux || Platform.isMacOS))
        ? databaseFactoryFfi
        : sqflite.databaseFactory;

    _db = await factory.openDatabase(
      filePath,
      options: sqflite.OpenDatabaseOptions(
        version: BreathCareSchema.databaseVersion,
        singleInstance: !_isInMemory,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
          await db.execute('PRAGMA secure_delete = ON;');
          if (!_isInMemory) {
            // WAL tăng độ bền ghi và hiệu năng đọc/ghi song song trên di động
            await db.rawQuery('PRAGMA journal_mode = WAL;');
          }
        },
        onCreate: (db, version) async {
          await _createSchemaAndSeed(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _runMigrations(db, oldVersion, newVersion);
        },
      ),
    );
    return _db!;
  }

  Future<sqflite.Database> get database async {
    if (isOpen) return _db!;
    return initialize();
  }

  static Future<void> _createSchemaAndSeed(sqflite.Database db) async {
    for (final ddl in BreathCareSchema.createStatementsV1) {
      await db.execute(ddl);
    }
    await _addProfileDetailsColumn(db);
    await _addHistoryPreviewColumns(db);
    await _seedDefaultProfileAndReminders(db);
    await db.insert(BreathCareSchema.tablePrivacyAuditLogs, <String, Object?>{
      'event_type': 'DB_INIT',
      'details':
          'Khởi tạo CSDL SQLite BreathCare v${BreathCareSchema.databaseVersion} (secure_delete=ON)',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  static Future<void> _runMigrations(
    sqflite.Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2 && newVersion >= 2) {
      await _addProfileDetailsColumn(db);
    }
    if (oldVersion < 3 && newVersion >= 3) {
      await _addHistoryPreviewColumns(db);
    }
  }

  static Future<void> _addHistoryPreviewColumns(sqflite.Database db) async {
    await db.execute(
      'ALTER TABLE ${BreathCareSchema.tableAssessments} ADD COLUMN history_summary TEXT',
    );
    await db.execute(
      'ALTER TABLE ${BreathCareSchema.tableAssessments} ADD COLUMN photo_thumbnail TEXT',
    );
  }

  static Future<void> _addProfileDetailsColumn(sqflite.Database db) =>
      db.execute(
        'ALTER TABLE ${BreathCareSchema.tableUserProfiles} '
        'ADD COLUMN encrypted_personal_details TEXT',
      );

  static Future<void> _seedDefaultProfileAndReminders(
    sqflite.Database db,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final defaultProfile = UserProfileRecord(
      id: BreathCareSchema.defaultProfileId,
      pseudonymCode: LocalPayloadCipher.generatePseudonymCode(),
      displayName: 'Thành viên BreathCare',
      ageGroup: '18-34',
      gender: 'unspecified',
      isLeftHanded: false,
      targetBrushDurationSec: 120,
      targetTongueCleanPerDay: 2,
      targetWaterMl: 2000,
      consentAiScreening: true,
      consentLocalStorage: true,
      consentResearchShare: false,
      consentUpdatedAt: now,
      createdAt: now,
      updatedAt: now,
    );

    await db.insert(
      BreathCareSchema.tableUserProfiles,
      defaultProfile.toRow(),
      conflictAlgorithm: sqflite.ConflictAlgorithm.ignore,
    );

    final defaultReminders = <CareReminder>[
      CareReminder(
        id: 'rem_morning_brush_tongue',
        profileId: BreathCareSchema.defaultProfileId,
        type: CareReminderType.brushTeeth,
        title: 'Chải răng & chải lưỡi buổi sáng',
        description: 'Chải răng đủ 2 phút và chải lưỡi nhẹ nhàng 3 đợt từ cuống ra đầu lưỡi.',
        hour: 7,
        minute: 0,
        targetDurationSec: 120,
        intervalDays: 1,
        isEnabled: true,
        isAutoGenerated: false,
        priority: 2,
        createdAt: now,
        updatedAt: now,
      ),
      CareReminder(
        id: 'rem_evening_hygiene',
        profileId: BreathCareSchema.defaultProfileId,
        type: CareReminderType.tongueScrape,
        title: 'Vệ sinh kẽ răng và chải lưỡi buổi tối',
        description: 'Làm sạch mảng bám trước khi ngủ giúp giảm vi khuẩn kỵ khí sinh mùi VSC qua đêm.',
        hour: 21,
        minute: 30,
        targetDurationSec: 120,
        intervalDays: 1,
        isEnabled: true,
        isAutoGenerated: false,
        priority: 2,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    for (final reminder in defaultReminders) {
      await db.insert(
        BreathCareSchema.tableCareReminders,
        reminder.toRow(),
        conflictAlgorithm: sqflite.ConflictAlgorithm.ignore,
      );
    }
  }

  /// Ghi nhật ký bảo mật cục bộ cho các thao tác dữ liệu nhạy cảm.
  Future<void> recordAuditEvent(String eventType, {String? details}) async {
    final db = await database;
    await db.insert(BreathCareSchema.tablePrivacyAuditLogs, <String, Object?>{
      'event_type': eventType,
      'details': details,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Xóa sạch toàn bộ dữ liệu cá nhân theo quyền của chủ thể dữ liệu (Mục 17.6.3),
  /// bật `secure_delete`, chạy `VACUUM` để xóa dấu vết vật lý và tái tạo hồ sơ trống.
  Future<void> secureWipeAllData({bool reseedDefaults = true}) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(BreathCareSchema.tableAssessmentAnswers);
      await txn.delete(BreathCareSchema.tableAssessmentCauses);
      await txn.delete(BreathCareSchema.tableAssessmentTongueRegions);
      await txn.delete(BreathCareSchema.tableAssessments);
      await txn.delete(BreathCareSchema.tableCareActivityLogs);
      await txn.delete(BreathCareSchema.tableCareReminders);
      await txn.delete(BreathCareSchema.tablePrivacyAuditLogs);
      await txn.delete(BreathCareSchema.tableUserProfiles);
    });

    if (!_isInMemory) {
      try {
        await db.execute('VACUUM;');
      } catch (_) {
        // Bỏ qua nếu nền tảng đang giữ transaction phụ
      }
    }

    if (reseedDefaults) {
      await _seedDefaultProfileAndReminders(db);
      await recordAuditEvent(
        'CLEAR_ALL_DATA',
        details: 'Người dùng đã xóa sạch dữ liệu cá nhân và tái tạo hồ sơ ẩn danh mới.',
      );
    }
  }

  /// Trả về số bản ghi từng bảng (phục vụ kiểm tra sức khỏe CSDL và hiển thị Hồ sơ).
  Future<Map<String, int>> getTableCounts() async {
    final db = await database;
    final counts = <String, int>{};
    for (final table in BreathCareSchema.allTables) {
      final res = await db.rawQuery('SELECT COUNT(*) AS cnt FROM $table');
      counts[table] = sqflite.Sqflite.firstIntValue(res) ?? 0;
    }
    return counts;
  }

  /// Xuất toàn bộ dữ liệu hồ sơ giả danh hóa sang JSON chuẩn lâm sàng (Mục 17.6.3 & Hồ sơ).
  Future<String> exportClinicalBundleJson() async {
    final db = await database;
    final profiles = await db.query(BreathCareSchema.tableUserProfiles);
    final assessments = await db.query(
      BreathCareSchema.tableAssessments,
      orderBy: 'created_at DESC',
    );
    final regions = await db.query(
      BreathCareSchema.tableAssessmentTongueRegions,
      orderBy: 'assessment_id, region_index ASC',
    );
    final causes = await db.query(BreathCareSchema.tableAssessmentCauses);
    final answers = await db.query(BreathCareSchema.tableAssessmentAnswers);
    final reminders = await db.query(
      BreathCareSchema.tableCareReminders,
      orderBy: 'hour ASC, minute ASC',
    );
    final logs = await db.query(
      BreathCareSchema.tableCareActivityLogs,
      orderBy: 'completed_at DESC',
      limit: 100,
    );

    final decryptedAssessments = <Map<String, Object?>>[];
    for (final row in assessments) {
      final copy = Map<String, Object?>.from(row);
      try {
        final field = EncryptedField(
          ciphertextBase64: row['encrypted_payload'] as String,
          ivBase64: row['payload_iv'] as String,
          macBase64: row['payload_mac'] as String,
        );
        final decodedPayload = jsonDecode(cipher.decryptField(field));
        copy['payload'] = decodedPayload;
      } catch (_) {
        copy['payload'] = null;
      }
      copy.remove('encrypted_payload');
      copy.remove('payload_iv');
      copy.remove('payload_mac');
      copy.remove('history_summary');
      copy.remove('photo_thumbnail');
      decryptedAssessments.add(copy);
    }

    final decryptedAnswers = <Map<String, Object?>>[];
    for (final row in answers) {
      final copy = Map<String, Object?>.from(row);
      final encDetail = row['encrypted_detail_text'] as String?;
      copy['detail_text'] = cipher.decryptCompactOrNull(encDetail) ?? '';
      copy.remove('encrypted_detail_text');
      decryptedAnswers.add(copy);
    }

    await recordAuditEvent(
      'EXPORT_DATA',
      details:
          'Xuất gói dữ liệu lâm sàng (${assessments.length} phiên đánh giá).',
    );

    final bundle = <String, Object?>{
      'schema_version': BreathCareSchema.databaseVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'privacy_mode': 'pseudonymized_local_only',
      'profiles': [
        for (final row in profiles)
          Map<String, Object?>.from(row)..remove('encrypted_personal_details'),
      ],
      'assessments': decryptedAssessments,
      'tongue_regions': regions,
      'causes': causes,
      'questionnaire_answers': decryptedAnswers,
      'care_reminders': reminders,
      'care_activity_logs': logs,
    };
    return const JsonEncoder.withIndent('  ').convert(bundle);
  }

  /// Lưu tệp JSON xuất ra bộ nhớ nội bộ ứng dụng và trả về đường dẫn tệp.
  Future<String> exportClinicalBundleToFile() async {
    final jsonContent = await exportClinicalBundleJson();
    final dirPath = _keyDirectoryPath != null
        ? p.dirname(_keyDirectoryPath!)
        : (await getApplicationSupportDirectory()).path;
    final exportsDir = Directory(p.join(dirPath, 'exports'));
    await exportsDir.create(recursive: true);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final filePath = p.join(
      exportsDir.path,
      'breathcare_clinical_export_$ts.json',
    );
    await File(filePath).writeAsString(jsonContent, flush: true);
    return filePath;
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
